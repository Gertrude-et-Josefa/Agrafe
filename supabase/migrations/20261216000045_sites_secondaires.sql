-- Sites secondaires (Ciel, Gamma… découlent de Douane) et retrait du champ « Identifiant douane »
-- des fiches viticoles : l'identifiant se tient désormais dans les Liens du client (site Douane).
-- Le champ est mis à la corbeille (deleted_at), les valeurs saisies restent en base. Structure seule. Rejouable.


alter table public.sites add column if not exists parent_id uuid references public.sites (id) on delete set null;

create or replace function public.verifier_coherence_site()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.parent_id is null then
    -- Un site qui a des sites secondaires ne peut pas devenir secondaire à son tour
    return new;
  end if;
  if new.parent_id = new.id then
    raise exception 'Un site ne peut pas découler de lui-même';
  end if;
  if not exists (select 1 from sites where id = new.parent_id and espace_id = new.espace_id and parent_id is null and deleted_at is null) then
    raise exception 'Site principal inconnu dans cet espace';
  end if;
  if exists (select 1 from sites where parent_id = new.id and deleted_at is null) then
    raise exception 'Ce site a déjà des sites secondaires';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence_parent on public.sites;
create trigger coherence_parent before insert or update of parent_id on public.sites
  for each row execute function public.verifier_coherence_site();


-- Champ « Identifiant douane » : plus créé pour les nouveaux espaces…
create or replace function public._installer_fiche_viticole(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_f uuid;
  v_r uuid;
begin
  update fiches_types set par_defaut = false where espace_id = p_espace and cible = 'entreprise' and par_defaut;
  insert into fiches_types (espace_id, cible, nom, par_defaut, ordre, origine) values (p_espace, 'entreprise', 'Viticole', true, 2, 'viticole') returning id into v_f;
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Identité', 1) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Type', 'liste', 1, null, true, array['Négociant vinificateur', 'Cave particulière', 'Coopérative']);
  perform _ajouter_champ(p_espace, v_r, 'Statut', 'liste', 2, null, true, array['SAS', 'SARL', 'EARL', 'SCEA', 'EI']);
  perform _ajouter_champ(p_espace, v_r, 'SIRET', 'texte', 3, 'siret');
  perform _ajouter_champ(p_espace, v_r, 'N° TVA', 'texte', 4);
  perform _ajouter_champ(p_espace, v_r, 'Lien Pappers', 'lien', 5, null, false);
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Coordonnées', 2) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Adresse', 'adresse', 1, 'adresse');
  perform _ajouter_champ(p_espace, v_r, 'Distance aller-retour (km)', 'nombre', 2, 'distance_ar_km', false);
  perform _ajouter_champ(p_espace, v_r, 'Téléphone', 'telephone', 3, 'telephone');
  perform _ajouter_champ(p_espace, v_r, 'E-mail', 'email', 4, 'email');
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Douanes', 3) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'CVI', 'texte', 1);
  perform _ajouter_champ(p_espace, v_r, 'N° d''accise', 'texte', 2);
  perform _ajouter_champ(p_espace, v_r, 'EORI', 'texte', 3);
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Fonctionnement', 4) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Interprofession', 'texte', 1);
  perform _ajouter_champ(p_espace, v_r, 'Logiciel utilisé', 'texte', 2, null, false);
  perform _ajouter_champ(p_espace, v_r, 'Fonctionnement', 'texte_long', 3, null, false);
end;
$$;

-- … et mis à la corbeille dans les fiches existantes
update public.champs c set deleted_at = now()
from public.rubriques r
where r.id = c.rubrique_id and r.nom = 'Douanes' and c.nom = 'Identifiant douane' and c.deleted_at is null;

-- Changement de fiche type d'une entreprise : les valeurs déjà saisies sont reprises dans les champs
-- de la nouvelle fiche qui portent le même nom (et le même type) ; pour une liste, le choix est repris
-- par son libellé. Rien n'est effacé : les valeurs de l'ancienne fiche restent en base.
create or replace function public.reprendre_valeurs_fiche()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ancienne uuid;
  v_nouvelle uuid;
begin
  v_ancienne := coalesce(old.fiche_type_id, (select id from fiches_types where espace_id = new.espace_id and cible = 'entreprise' and par_defaut and deleted_at is null limit 1));
  v_nouvelle := coalesce(new.fiche_type_id, (select id from fiches_types where espace_id = new.espace_id and cible = 'entreprise' and par_defaut and deleted_at is null limit 1));
  if v_ancienne is null or v_nouvelle is null or v_ancienne = v_nouvelle then
    return new;
  end if;

  insert into valeurs_champs (champ_id, cible_id, espace_id, valeur)
  select cn.id, new.id, new.espace_id,
    case
      when cn.type = 'liste' then to_jsonb((select o2.id from options_champs o1 join options_champs o2 on o2.champ_id = cn.id and lower(trim(o2.libelle)) = lower(trim(o1.libelle)) and o2.deleted_at is null
                                            where o1.id::text = v.valeur #>> '{}' limit 1))
      when cn.type = 'choix_multiples' then (select jsonb_agg(o2.id) from jsonb_array_elements_text(v.valeur) x(id)
                                            join options_champs o1 on o1.id::text = x.id
                                            join options_champs o2 on o2.champ_id = cn.id and lower(trim(o2.libelle)) = lower(trim(o1.libelle)) and o2.deleted_at is null)
      else v.valeur
    end
  from valeurs_champs v
  join champs ca on ca.id = v.champ_id and ca.deleted_at is null
  join rubriques ra on ra.id = ca.rubrique_id and ra.fiche_type_id = v_ancienne
  join lateral (
    select c.* from champs c join rubriques r on r.id = c.rubrique_id
    where r.fiche_type_id = v_nouvelle and c.deleted_at is null and r.deleted_at is null
      and lower(trim(c.nom)) = lower(trim(ca.nom)) and c.type = ca.type
    order by r.ordre, c.ordre limit 1
  ) cn on true
  where v.cible_id = new.id and v.valeur is not null and v.valeur <> 'null'::jsonb and v.valeur <> '""'::jsonb
  on conflict (champ_id, cible_id) do nothing;

  -- Une liste dont le libellé n'existe pas dans la nouvelle fiche ne laisse pas de valeur vide
  delete from valeurs_champs where cible_id = new.id and valeur = 'null'::jsonb;
  return new;
end;
$$;
drop trigger if exists reprise_valeurs on public.entreprises;
create trigger reprise_valeurs after update of fiche_type_id on public.entreprises
  for each row execute function public.reprendre_valeurs_fiche();
