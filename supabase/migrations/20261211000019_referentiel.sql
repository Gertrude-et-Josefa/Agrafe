-- =====================================================================
-- Agrafe : migration 19, le référentiel viticole
--   * Le référentiel (codes INAO, SIQO, codes négociants, NC8) est commun
--     à tous les prestataires. Il n'est visible que des administratrices
--     Gertrude & Josefa, en lecture ; il se met à jour dans Supabase
--     (import CSV dans la table referentiel_viticole).
--   * Chaque prestataire pioche les appellations qu'il gère : elles sont
--     copiées dans sa base Appellations, avec tous leurs codes. Il y
--     ajoute lui-même ses codes interpro et DRM.
--   * Les cuvées reçoivent leurs cépages.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Administratrices (ajoutées à la main dans Supabase)
-- ---------------------------------------------------------------------
create table if not exists public.administrateurs (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  created_at  timestamptz not null default now()
);
alter table public.administrateurs enable row level security;
drop policy if exists lecture on public.administrateurs;
create policy lecture on public.administrateurs for select to authenticated using (user_id = auth.uid());
grant select on public.administrateurs to authenticated;
revoke all on public.administrateurs from anon;

create or replace function public.est_administrateur()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from administrateurs where user_id = auth.uid());
$$;
grant execute on function public.est_administrateur() to authenticated;

-- ---------------------------------------------------------------------
-- 2. Le référentiel : une ligne par code INAO
-- ---------------------------------------------------------------------
create table if not exists public.referentiel_viticole (
  code_inao       text primary key,
  siqo            text,
  appellation     text,
  libelle         text not null,
  couleur         text,
  type            text,
  code_negociant  text,
  nc8_moins_2l    text,
  nc8_2_10l       text,
  nc8_plus_10l    text,
  mis_a_jour      timestamptz not null default now()
);
create index if not exists referentiel_par_appellation on public.referentiel_viticole (siqo, appellation);

alter table public.referentiel_viticole enable row level security;
drop policy if exists lecture on public.referentiel_viticole;
create policy lecture on public.referentiel_viticole for select to authenticated using (public.est_administrateur());
grant select on public.referentiel_viticole to authenticated;
revoke all on public.referentiel_viticole from anon;

-- ---------------------------------------------------------------------
-- 3. Base Appellations du prestataire : une ligne par code, reprise du
--    référentiel, plus ses propres codes interpro et DRM
-- ---------------------------------------------------------------------
create or replace function public._colonnes_appellations(p_espace uuid, p_onglet uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c record;
begin
  -- L'ancienne première colonne « Appellation » (cle nom) devient « Libellé »
  update bases_colonnes set nom = 'Libellé', cle = 'libelle'
   where onglet_id = p_onglet and cle = 'nom' and deleted_at is null;
  for c in select * from (values
      ('Libellé', 'texte', 'libelle', '{}'::text[], 1),
      ('Appellation', 'texte', 'appellation', '{}'::text[], 2),
      ('SIQO', 'liste', 'siqo', array['AOP', 'IGP', 'VSIG'], 3),
      ('Couleur', 'liste', 'couleur', '{}'::text[], 4),
      ('Type', 'liste', 'type', '{}'::text[], 5),
      ('Code INAO', 'code', 'code_inao', '{}'::text[], 6),
      ('Code négociant', 'code', 'code_negociant', '{}'::text[], 7),
      ('NC8 moins de 2 L', 'code', 'nc8_moins_2l', '{}'::text[], 8),
      ('NC8 2 à 10 L', 'code', 'nc8_2_10l', '{}'::text[], 9),
      ('NC8 plus de 10 L', 'code', 'nc8_plus_10l', '{}'::text[], 10),
      ('Code interpro', 'code', 'code_interpro', '{}'::text[], 11),
      ('Code DRM', 'code', 'code_drm', '{}'::text[], 12)
    ) as v(nom, type, cle, options, ordre) loop
    if exists (select 1 from bases_colonnes where onglet_id = p_onglet and cle = c.cle and deleted_at is null) then
      update bases_colonnes set ordre = c.ordre where onglet_id = p_onglet and cle = c.cle and deleted_at is null;
    else
      insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre)
      values (p_espace, p_onglet, c.nom, c.type, c.cle, c.options, c.ordre);
    end if;
  end loop;
end;
$$;
revoke all on function public._colonnes_appellations(uuid, uuid) from public, anon, authenticated;

-- Base de départ du pack viticole : Appellations et Cépages, vides
create or replace function public._installer_base_viticole(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_app uuid;
begin
  update bases_onglets set archived_at = null
   where espace_id = p_espace and origine in ('appellations', 'cepages') and deleted_at is null;

  select id into v_app from bases_onglets where espace_id = p_espace and origine = 'appellations' and deleted_at is null limit 1;
  if v_app is null then
    insert into bases_onglets (espace_id, nom, ordre, origine) values (p_espace, 'Appellations', 1, 'appellations') returning id into v_app;
  end if;
  perform _colonnes_appellations(p_espace, v_app);

  if not exists (select 1 from bases_onglets where espace_id = p_espace and origine = 'cepages' and deleted_at is null) then
    with o as (
      insert into bases_onglets (espace_id, nom, ordre, origine) values (p_espace, 'Cépages', 2, 'cepages') returning id
    )
    insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre)
    select p_espace, o.id, x.nom, x.type, x.cle, x.options, x.ordre from o,
      (values ('Cépage', 'texte', 'nom', '{}'::text[], 1), ('Couleur', 'liste', 'couleur', array['Noir', 'Blanc', 'Gris', 'Rose'], 2)) as x(nom, type, cle, options, ordre);
  end if;

  -- Les onglets Codes DAE et Codes récolte de la première version sont remplacés
  -- par les codes de chaque appellation : retirés s'ils sont restés vides.
  update bases_onglets o set deleted_at = now()
   where o.espace_id = p_espace and o.origine in ('codes_dae', 'codes_recolte') and o.deleted_at is null
     and not exists (select 1 from bases_lignes l where l.onglet_id = o.id and l.deleted_at is null);
end;
$$;
revoke all on function public._installer_base_viticole(uuid) from public, anon, authenticated;

-- Mise à niveau des espaces où le pack est déjà actif
do $$
declare
  e uuid;
begin
  for e in select id from espaces where pack = 'viticole' and deleted_at is null loop
    perform _installer_base_viticole(e);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Piocher dans le référentiel (sans le voir)
-- ---------------------------------------------------------------------
create or replace function public.chercher_appellations(p_espace uuid, p_texte text)
returns table (siqo text, appellation text, codes bigint, deja boolean)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_onglet uuid;
  v_col uuid;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  select id into v_onglet from bases_onglets where espace_id = p_espace and origine = 'appellations' and deleted_at is null limit 1;
  select id into v_col from bases_colonnes where onglet_id = v_onglet and cle = 'code_inao' and deleted_at is null limit 1;
  return query
    select r.siqo, r.appellation, count(*),
           bool_and(exists (select 1 from bases_lignes l where l.onglet_id = v_onglet and l.deleted_at is null
                              and l.valeurs ->> v_col::text = r.code_inao))
      from referentiel_viticole r
     where r.appellation is not null
       and (coalesce(trim(p_texte), '') = '' or unaccent_simple(r.appellation) like '%' || unaccent_simple(p_texte) || '%')
     group by r.siqo, r.appellation
     order by r.siqo, r.appellation
     limit 60;
end;
$$;
grant execute on function public.chercher_appellations(uuid, text) to authenticated;

-- Comparaison sans accents ni majuscules (sans dépendre d'une extension)
create or replace function public.unaccent_simple(t text)
returns text
language sql
immutable
as $$
  select lower(translate(coalesce(t, ''),
    'ÀÁÂÃÄÅàáâãäåÈÉÊËèéêëÌÍÎÏìíîïÒÓÔÕÖòóôõöÙÚÛÜùúûüÇçÿŸ',
    'AAAAAAaaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCcyY'));
$$;

-- Ajoute à la base du prestataire tous les codes d'une appellation
create or replace function public.ajouter_appellation(p_espace uuid, p_siqo text, p_appellation text)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_onglet uuid;
  v_n integer;
  col jsonb;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  if not exists (select 1 from espaces where id = p_espace and pack = 'viticole') then
    raise exception 'Le pack viticole n''est pas actif';
  end if;
  perform _installer_base_viticole(p_espace);
  select id into v_onglet from bases_onglets where espace_id = p_espace and origine = 'appellations' and deleted_at is null limit 1;
  select jsonb_object_agg(cle, id) into col from bases_colonnes where onglet_id = v_onglet and cle is not null and deleted_at is null;

  insert into bases_lignes (espace_id, onglet_id, valeurs)
  select p_espace, v_onglet, jsonb_strip_nulls(jsonb_build_object(
           col ->> 'libelle', r.libelle,
           col ->> 'appellation', r.appellation,
           col ->> 'siqo', r.siqo,
           col ->> 'couleur', nullif(r.couleur, ''),
           col ->> 'type', nullif(r.type, ''),
           col ->> 'code_inao', r.code_inao,
           col ->> 'code_negociant', nullif(r.code_negociant, ''),
           col ->> 'nc8_moins_2l', nullif(r.nc8_moins_2l, ''),
           col ->> 'nc8_2_10l', nullif(r.nc8_2_10l, ''),
           col ->> 'nc8_plus_10l', nullif(r.nc8_plus_10l, '')))
    from referentiel_viticole r
   where r.siqo is not distinct from p_siqo and r.appellation = p_appellation
     and not exists (select 1 from bases_lignes l where l.onglet_id = v_onglet and l.deleted_at is null
                       and l.valeurs ->> (col ->> 'code_inao') = r.code_inao)
   order by r.code_inao;
  get diagnostics v_n = row_count;

  -- Les valeurs reprises complètent les listes de choix (couleur, type)
  update bases_colonnes c set options = (
      select coalesce(array_agg(distinct v order by v), '{}') from (
        select unnest(c.options) v
        union select l.valeurs ->> c.id::text from bases_lignes l
         where l.onglet_id = v_onglet and l.deleted_at is null and l.valeurs ? c.id::text) x where v is not null and v <> '')
   where c.onglet_id = v_onglet and c.cle in ('couleur', 'type') and c.deleted_at is null;

  insert into journal (espace_id, user_id, action, table_nom, ligne_id, details)
  values (p_espace, auth.uid(), 'referentiel', 'bases_lignes', v_onglet::text,
          jsonb_build_object('appellation', p_appellation, 'siqo', p_siqo, 'lignes', v_n));
  return v_n;
end;
$$;
revoke all on function public.ajouter_appellation(uuid, text, text) from public, anon;
grant execute on function public.ajouter_appellation(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------
-- 5. Cuvées : encépagement (lignes de l'onglet Cépages)
-- ---------------------------------------------------------------------
alter table public.cuvees add column if not exists cepages uuid[] not null default '{}';
