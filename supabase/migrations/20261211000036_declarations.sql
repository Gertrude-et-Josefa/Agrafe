-- Référentiel des déclarations : toutes les déclarations, leurs échéances (date fixe ou délai) et leur origine
-- (cahier des charges, formulaire, plan de contrôle). Données du pack 66. Rejouable.

alter table public.referentiel_declarations
  add column if not exists cle            text,
  add column if not exists pack           text,
  add column if not exists intitule       text,
  add column if not exists portee         text not null default 'Toutes',
  add column if not exists destinataire   text,
  add column if not exists type_echeance  text,
  add column if not exists annee_libelle  text,   -- année hors millésime (« Année avant plantation »)
  add column if not exists delai          smallint,
  add column if not exists unite          text,
  add column if not exists evenement      text,
  add column if not exists periodicite    text,
  add column if not exists obligatoire    text,
  add column if not exists conditions     text,
  add column if not exists origine        text;

-- Plusieurs lignes par appellation et déclaration (portées, origines) : l'ancienne unicité saute
do $$
declare c text;
begin
  for c in
    select conname from pg_constraint
     where conrelid = 'public.referentiel_declarations'::regclass and contype in ('u', 'c')
       and (conname like '%siqo%appellation%' or conname like '%declaration_check%')
  loop
    execute format('alter table public.referentiel_declarations drop constraint %I', c);
  end loop;
end;
$$;
create unique index if not exists referentiel_declarations_cle on public.referentiel_declarations (cle);
create index if not exists referentiel_declarations_appellation on public.referentiel_declarations (appellation, declaration);

-- Comparaison de libellés sans accents ni casse
create or replace function public._norm(p text)
returns text
language sql
immutable
as $$
  select trim(regexp_replace(lower(translate(coalesce(p, ''),
    'àâäáãéèêëíìîïóòôöõúùûüçÀÂÄÁÃÉÈÊËÍÌÎÏÓÒÔÖÕÚÙÛÜÇ''’-',
    'aaaaaeeeeiiiiooooouuuucaaaaaeeeeiiiiooooouuuuc   ')), '\s+', ' ', 'g'));
$$;
revoke all on function public._norm(text) from public, anon;
grant execute on function public._norm(text) to authenticated;

-- Déclaration d'identification : tâche sans échéance
alter table public.taches_catalogue drop constraint if exists taches_catalogue_special_check;
alter table public.taches_catalogue add constraint taches_catalogue_special_check
  check (special is null or special in ('revendication', 'conditionnement', 'transaction_vrac', 'repli', 'declassement',
                                        'renonciation', 'changement_denomination', 'identification'));
alter table public.trames drop constraint if exists trames_declaration_check;
alter table public.trames add constraint trames_declaration_check
  check (declaration is null or declaration in ('revendication', 'conditionnement', 'transaction_vrac', 'repli', 'declassement',
                                                'renonciation', 'changement_denomination', 'identification'));

create or replace function public.generer_speciales(p_espace uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  a record;
  p record;
  r record;
  v_statut uuid;
  v_ech date;
  n int := 0;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  select id into v_statut from statuts_taches where espace_id = p_espace and cle = 'a_faire' and deleted_at is null;

  for a in
    select ta.*, c.nom as nom_tache, c.special
      from taches_assignees ta
      join taches_catalogue c on c.id = ta.catalogue_id
     where ta.espace_id = p_espace and ta.deleted_at is null
       and c.deleted_at is null and c.archived_at is null and c.special in ('revendication', 'identification')
  loop
    -- Identification : une seule tâche, sans échéance (jamais recréée si supprimée)
    if a.special = 'identification' then
      if not exists (select 1 from taches where assignation_speciale = a.id) then
        insert into taches (espace_id, catalogue_id, assignation_speciale, client_id, entreprise_id, nom, statut_id)
        values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom_tache, v_statut);
        n := n + 1;
      end if;
      continue;
    end if;
    -- une tâche par appellation des cuvées de l'entreprise et par millésime
    for p in
      select distinct _valeur_base(cu.appellation_id, 'siqo') as siqo,
                      _valeur_base(cu.appellation_id, 'appellation') as appellation,
                      m as millesime
        from cuvees cu, unnest(cu.millesimes) m
       where cu.entreprise_id = a.entreprise_id and cu.deleted_at is null and cu.archived_at is null
         and cu.appellation_id is not null
    loop
      continue when p.appellation is null or p.millesime is null;
      -- date fixe de revendication : portée « Toutes » d'abord, puis cahier des charges, puis la plus proche
      select * into r from referentiel_declarations d
       where d.declaration = 'revendication' and _norm(d.appellation) = _norm(p.appellation)
         and (d.siqo is null or p.siqo is null or d.siqo = p.siqo)
         and d.echeance_jour is not null and d.echeance_mois is not null and d.annee_libelle is null
       order by (d.portee = 'Toutes') desc, (d.origine = 'Cahier des charges') desc, d.decalage_annee, d.echeance_mois, d.echeance_jour
       limit 1;
      v_ech := null;
      if found and r.echeance_jour is not null and r.echeance_mois is not null then
        v_ech := make_date(p.millesime + r.decalage_annee, r.echeance_mois,
                   least(r.echeance_jour::int, extract(day from (make_date(p.millesime + r.decalage_annee, r.echeance_mois, 1) + interval '1 month - 1 day'))::int));
      end if;
      continue when a.fin_le is not null and v_ech is not null and v_ech > a.fin_le;
      insert into taches (espace_id, catalogue_id, assignation_speciale, client_id, entreprise_id, nom, echeance, statut_id, appellation, millesime)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id,
              concat_ws(' ', a.nom_tache, p.siqo, p.appellation, p.millesime::text), v_ech, v_statut, p.appellation, p.millesime)
      on conflict (assignation_speciale, appellation, millesime) where assignation_speciale is not null
      do update set echeance = coalesce(taches.echeance, excluded.echeance)
        where taches.echeance is null and excluded.echeance is not null and taches.fait_le is null and taches.deleted_at is null;
      if found then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end;
$$;
revoke all on function public.generer_speciales(uuid) from public, anon;
grant execute on function public.generer_speciales(uuid) to authenticated;

-- Données : aucune ici. Elles seront chargées après validation du référentiel (supabase/donnees/declarations_sql.py).
