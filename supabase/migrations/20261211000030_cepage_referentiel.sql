-- =====================================================================
-- Agrafe : migration 30
-- Référentiel viticole : colonne Cépage, tirée uniquement de la liste des
-- cépages de cuve fournie (le cépage doit être écrit dans le libellé).
-- La colonne arrive aussi dans les bases Appellations des prestataires.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.referentiel_viticole add column if not exists cepage text;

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
      ('Code interpro', 'code', 'code_interpro', '{}'::text[], 12),
      ('Code DRM', 'code', 'code_drm', '{}'::text[], 13)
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

-- Mise à niveau des espaces où le pack est déjà actif : la colonne Cépage s'ajoute
do $$
declare
  e uuid;
begin
  for e in select id from espaces where pack = 'viticole' and deleted_at is null loop
    perform _installer_base_viticole(e);
  end loop;
end;
$$;
