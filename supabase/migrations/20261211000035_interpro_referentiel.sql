-- =====================================================================
-- Agrafe : migration 35
-- Référentiel viticole : codes vinicoles interprofessionnels (DAE) pour
-- chaque contenant, tirés du fichier officiel « Codes vinicoles
-- interprofessionnels 2026 ». Les colonnes arrivent dans les bases
-- Appellations des prestataires ; les lignes déjà reprises se complètent
-- (cases vides seulement) avec completer_appellations().
-- À passer après la 34. Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.referentiel_viticole add column if not exists interpro_moins_2l text;
alter table public.referentiel_viticole add column if not exists interpro_2_10l text;
alter table public.referentiel_viticole add column if not exists interpro_plus_10l text;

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
      ('Cépage', 'texte', 'cepage', '{}'::text[], 5),
      ('Type', 'liste', 'type', '{}'::text[], 6),
      ('Code INAO', 'code', 'code_inao', '{}'::text[], 7),
      ('Code négociant', 'code', 'code_negociant', '{}'::text[], 8),
      ('NC8 moins de 2 L', 'code', 'nc8_moins_2l', '{}'::text[], 9),
      ('NC8 2 à 10 L', 'code', 'nc8_2_10l', '{}'::text[], 10),
      ('NC8 plus de 10 L', 'code', 'nc8_plus_10l', '{}'::text[], 11),
      ('Interpro moins de 2 L', 'code', 'interpro_moins_2l', '{}'::text[], 12),
      ('Interpro 2 à 10 L', 'code', 'interpro_2_10l', '{}'::text[], 13),
      ('Interpro plus de 10 L', 'code', 'interpro_plus_10l', '{}'::text[], 14),
      ('Code interpro', 'code', 'code_interpro', '{}'::text[], 15),
      ('Code DRM', 'code', 'code_drm', '{}'::text[], 16)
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
           col ->> 'cepage', nullif(r.cepage, ''),
           col ->> 'type', nullif(r.type, ''),
           col ->> 'code_inao', r.code_inao,
           col ->> 'code_negociant', nullif(r.code_negociant, ''),
           col ->> 'nc8_moins_2l', nullif(r.nc8_moins_2l, ''),
           col ->> 'nc8_2_10l', nullif(r.nc8_2_10l, ''),
           col ->> 'nc8_plus_10l', nullif(r.nc8_plus_10l, ''),
           col ->> 'interpro_moins_2l', nullif(r.interpro_moins_2l, ''),
           col ->> 'interpro_2_10l', nullif(r.interpro_2_10l, ''),
           col ->> 'interpro_plus_10l', nullif(r.interpro_plus_10l, '')))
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


-- Complète les lignes déjà reprises dans les bases Appellations (cases vides seulement :
-- rien de ce qui a été saisi n'est remplacé). À lancer après chaque import du référentiel.
create or replace function public.completer_appellations()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  e uuid;
  v_onglet uuid;
  col jsonb;
  v_n integer := 0;
  v_k integer;
  cle text;
begin
  if auth.uid() is not null and not public.est_administrateur() then
    raise exception 'Accès refusé';
  end if;
  for e in select id from espaces where pack = 'viticole' and deleted_at is null loop
    perform _installer_base_viticole(e);
    select id into v_onglet from bases_onglets where espace_id = e and origine = 'appellations' and deleted_at is null limit 1;
    if v_onglet is null then continue; end if;
    select jsonb_object_agg(c.cle, c.id) into col from bases_colonnes c where c.onglet_id = v_onglet and c.cle is not null and c.deleted_at is null;
    foreach cle in array array['nc8_moins_2l', 'nc8_2_10l', 'nc8_plus_10l', 'interpro_moins_2l', 'interpro_2_10l', 'interpro_plus_10l', 'cepage'] loop
      if col ->> cle is null or col ->> 'code_inao' is null then continue; end if;
      execute format(
        'update bases_lignes l set valeurs = l.valeurs || jsonb_build_object(%L, r.%I)
           from referentiel_viticole r
          where l.onglet_id = %L and l.deleted_at is null
            and r.code_inao = l.valeurs ->> %L
            and coalesce(r.%I, '''') <> ''''
            and coalesce(l.valeurs ->> %L, '''') = ''''',
        col ->> cle, cle, v_onglet, col ->> 'code_inao', cle, col ->> cle);
      get diagnostics v_k = row_count;
      v_n := v_n + v_k;
    end loop;
  end loop;
  return v_n;
end;
$$;
revoke all on function public.completer_appellations() from public, anon;
grant execute on function public.completer_appellations() to authenticated;

-- Mise à niveau des espaces où le pack est déjà actif : colonnes ajoutées, cases complétées
select public.completer_appellations();
