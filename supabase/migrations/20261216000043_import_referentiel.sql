-- Référentiel viticole : catégorie accise (donnée de pack) et import en deux temps.
-- 1. le fichier CSV est chargé dans la table d'attente referentiel_import (éditeur de tables Supabase) ;
-- 2. select appliquer_referentiel(); reporte les lignes dans referentiel_viticole (ajout ou mise à jour
--    par code INAO) et vide la table d'attente. Aucune ligne du référentiel n'est supprimée : les codes
--    absents du fichier sont seulement comptés. Structure seule, aucune donnée. Rejouable.

alter table public.referentiel_viticole add column if not exists categorie_accise text;

create table if not exists public.referentiel_import (
  code_inao         text,
  siqo              text,
  appellation       text,
  vignoble          text,
  libelle           text,
  couleur           text,
  cepage            text,
  type              text,
  code_negociant    text,
  nc8_moins_2l      text,
  nc8_2_10l         text,
  nc8_plus_10l      text,
  interpro_moins_2l text,
  interpro_2_10l    text,
  interpro_plus_10l text,
  categorie_accise  text
);
-- Table d'attente : invisible depuis l'application, remplie seulement depuis le tableau de bord Supabase
alter table public.referentiel_import enable row level security;
revoke all on public.referentiel_import from anon, authenticated;

create or replace function public.appliquer_referentiel()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ajoutees int;
  v_maj int;
  v_absentes int;
  v_rejetees int;
begin
  -- Depuis l'application (jeton d'un utilisateur) : administratrice seulement ; depuis l'éditeur SQL : autorisé
  if auth.uid() is not null and not est_administrateur() then
    raise exception 'Réservé à l''administratrice';
  end if;

  -- Lignes inutilisables (sans code ou sans libellé) : comptées, pas importées
  select count(*) into v_rejetees from referentiel_import
  where nullif(trim(code_inao), '') is null or nullif(trim(libelle), '') is null;

  with source as (
    select distinct on (trim(code_inao))
      trim(code_inao) as code_inao,
      nullif(trim(siqo), '') as siqo, nullif(trim(appellation), '') as appellation, nullif(trim(vignoble), '') as vignoble,
      trim(libelle) as libelle, nullif(trim(couleur), '') as couleur, nullif(trim(cepage), '') as cepage, nullif(trim(type), '') as type,
      nullif(trim(code_negociant), '') as code_negociant,
      nullif(trim(nc8_moins_2l), '') as nc8_moins_2l, nullif(trim(nc8_2_10l), '') as nc8_2_10l, nullif(trim(nc8_plus_10l), '') as nc8_plus_10l,
      nullif(trim(interpro_moins_2l), '') as interpro_moins_2l, nullif(trim(interpro_2_10l), '') as interpro_2_10l,
      nullif(trim(interpro_plus_10l), '') as interpro_plus_10l, nullif(trim(categorie_accise), '') as categorie_accise
    from referentiel_import
    where nullif(trim(code_inao), '') is not null and nullif(trim(libelle), '') is not null
    order by trim(code_inao)
  ), ecrites as (
    insert into referentiel_viticole as r (code_inao, siqo, appellation, vignoble, libelle, couleur, cepage, type, code_negociant,
      nc8_moins_2l, nc8_2_10l, nc8_plus_10l, interpro_moins_2l, interpro_2_10l, interpro_plus_10l, categorie_accise, mis_a_jour)
    select s.*, now() from source s
    on conflict (code_inao) do update set
      siqo = excluded.siqo, appellation = excluded.appellation, vignoble = excluded.vignoble, libelle = excluded.libelle,
      couleur = excluded.couleur, cepage = excluded.cepage, type = excluded.type, code_negociant = excluded.code_negociant,
      nc8_moins_2l = excluded.nc8_moins_2l, nc8_2_10l = excluded.nc8_2_10l, nc8_plus_10l = excluded.nc8_plus_10l,
      interpro_moins_2l = excluded.interpro_moins_2l, interpro_2_10l = excluded.interpro_2_10l,
      interpro_plus_10l = excluded.interpro_plus_10l, categorie_accise = excluded.categorie_accise, mis_a_jour = now()
    returning (xmax = 0) as nouvelle
  )
  select count(*) filter (where nouvelle), count(*) filter (where not nouvelle) into v_ajoutees, v_maj from ecrites;

  select count(*) into v_absentes from referentiel_viticole r
  where not exists (select 1 from referentiel_import i where trim(i.code_inao) = r.code_inao);

  delete from referentiel_import;

  return jsonb_build_object('ajoutees', v_ajoutees, 'mises_a_jour', v_maj, 'absentes_du_fichier', v_absentes, 'rejetees', v_rejetees);
end;
$$;
revoke all on function public.appliquer_referentiel() from public, anon;
grant execute on function public.appliquer_referentiel() to authenticated;
