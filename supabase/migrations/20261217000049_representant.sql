-- =====================================================================
-- Agrafe : migration 49
-- Fiches entreprise : champ « Représentant » (texte) en fin de rubrique Identité
-- de toutes les fiches entreprise, pour le bloc « Copier pour les douanes ».
-- Structure seule, rejouable.
-- =====================================================================

create or replace function public._ajouter_representant(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_r record;
begin
  for v_r in
    select r.id from rubriques r join fiches_types f on f.id = r.fiche_type_id
    where r.espace_id = p_espace and f.cible = 'entreprise' and r.nom = 'Identité' and r.deleted_at is null and f.deleted_at is null
  loop
    if not exists (select 1 from champs where rubrique_id = v_r.id and nom = 'Représentant' and deleted_at is null) then
      perform _ajouter_champ(p_espace, v_r.id, 'Représentant', 'texte',
        (select coalesce(max(ordre), 0) + 1 from champs where rubrique_id = v_r.id and deleted_at is null));
    end if;
  end loop;
end;
$$;
revoke all on function public._ajouter_representant(uuid) from public, anon, authenticated;

create or replace function public.installer_fiches_types(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_viti boolean;
  v_f uuid;
  v_r uuid;
  v_def uuid;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  -- Verrou : deux appels simultanés n'installent pas deux fois
  perform pg_advisory_xact_lock(hashtext('fiches_types:' || p_espace::text));
  if exists (select 1 from fiches_types where espace_id = p_espace) then
    return;
  end if;
  select coalesce(pack = 'viticole', false) into v_viti from espaces where id = p_espace;

  -- Fiche client
  insert into fiches_types (espace_id, cible, nom, par_defaut, ordre) values (p_espace, 'client', 'Fiche client', true, 0) returning id into v_f;
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Informations', 1);

  -- Fiche entreprise par défaut
  insert into fiches_types (espace_id, cible, nom, par_defaut, ordre) values (p_espace, 'entreprise', 'Par défaut', true, 1) returning id into v_def;
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_def, 'Identité', 1) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'SIRET', 'texte', 1, 'siret');
  perform _ajouter_champ(p_espace, v_r, 'N° TVA', 'texte', 2);
  perform _ajouter_champ(p_espace, v_r, 'Lien Pappers', 'lien', 3, null, false);
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_def, 'Coordonnées', 2) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Adresse', 'adresse', 1, 'adresse');
  perform _ajouter_champ(p_espace, v_r, 'Distance aller-retour (km)', 'nombre', 2, 'distance_ar_km', false);
  perform _ajouter_champ(p_espace, v_r, 'Téléphone', 'telephone', 3, 'telephone');
  perform _ajouter_champ(p_espace, v_r, 'E-mail', 'email', 4, 'email');

  if v_viti then
    perform _installer_fiche_viticole(p_espace);
  end if;
  perform _ajouter_statut(p_espace);
  perform _ajouter_representant(p_espace);
end;
$$;
revoke all on function public.installer_fiches_types(uuid) from public, anon;
grant execute on function public.installer_fiches_types(uuid) to authenticated;

-- Espaces existants
do $$
declare v_e uuid;
begin
  for v_e in select distinct espace_id from fiches_types loop
    perform public._ajouter_representant(v_e);
  end loop;
end $$;
