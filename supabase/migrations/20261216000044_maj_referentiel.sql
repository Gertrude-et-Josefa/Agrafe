-- Mise à jour du référentiel depuis le menu Administrateur : le fichier Excel est lu dans le navigateur,
-- envoyé par paquets dans la table d'attente, comparé au référentiel (aperçu), puis appliqué
-- par appliquer_referentiel() (migration 43). Administratrice seulement. Structure seule. Rejouable.

create or replace function public._admin_referentiel()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and not est_administrateur() then
    raise exception 'Réservé à l''administratrice';
  end if;
end;
$$;
revoke all on function public._admin_referentiel() from public, anon, authenticated;

-- Charge un paquet de lignes ; p_debut vide d'abord la table d'attente
create or replace function public.charger_referentiel(p_lignes jsonb, p_debut boolean default false)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n integer;
begin
  perform _admin_referentiel();
  if p_debut then
    delete from referentiel_import;
  end if;
  insert into referentiel_import
  select * from jsonb_populate_recordset(null::referentiel_import, coalesce(p_lignes, '[]'::jsonb));
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
revoke all on function public.charger_referentiel(jsonb, boolean) from public, anon;
grant execute on function public.charger_referentiel(jsonb, boolean) to authenticated;

-- Compare la table d'attente au référentiel sans rien modifier
create or replace function public.apercu_referentiel()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  perform _admin_referentiel();
  with s as (
    select distinct on (trim(code_inao)) trim(code_inao) as code_inao,
      nullif(trim(siqo), '') siqo, nullif(trim(appellation), '') appellation, nullif(trim(vignoble), '') vignoble,
      trim(libelle) libelle, nullif(trim(couleur), '') couleur, nullif(trim(cepage), '') cepage, nullif(trim(type), '') type,
      nullif(trim(code_negociant), '') code_negociant, nullif(trim(nc8_moins_2l), '') nc8_moins_2l, nullif(trim(nc8_2_10l), '') nc8_2_10l,
      nullif(trim(nc8_plus_10l), '') nc8_plus_10l, nullif(trim(interpro_moins_2l), '') interpro_moins_2l,
      nullif(trim(interpro_2_10l), '') interpro_2_10l, nullif(trim(interpro_plus_10l), '') interpro_plus_10l,
      nullif(trim(categorie_accise), '') categorie_accise
    from referentiel_import
    where nullif(trim(code_inao), '') is not null and nullif(trim(libelle), '') is not null
    order by trim(code_inao)
  )
  select jsonb_build_object(
    'lignes', (select count(*) from referentiel_import),
    'nouvelles', (select count(*) from s where not exists (select 1 from referentiel_viticole r where r.code_inao = s.code_inao)),
    'modifiees', (select count(*) from s join referentiel_viticole r using (code_inao)
                  where (s.siqo, s.appellation, s.vignoble, s.libelle, s.couleur, s.cepage, s.type, s.code_negociant, s.nc8_moins_2l, s.nc8_2_10l,
                         s.nc8_plus_10l, s.interpro_moins_2l, s.interpro_2_10l, s.interpro_plus_10l, s.categorie_accise)
                        is distinct from
                        (r.siqo, r.appellation, r.vignoble, r.libelle, r.couleur, r.cepage, r.type, r.code_negociant, r.nc8_moins_2l, r.nc8_2_10l,
                         r.nc8_plus_10l, r.interpro_moins_2l, r.interpro_2_10l, r.interpro_plus_10l, r.categorie_accise)),
    'absentes', (select count(*) from referentiel_viticole r where not exists (select 1 from s where s.code_inao = r.code_inao)),
    'rejetees', (select count(*) from referentiel_import where nullif(trim(code_inao), '') is null or nullif(trim(libelle), '') is null),
    'exemples_modifiees', (select coalesce(jsonb_agg(x), '[]') from (
        select s.code_inao, r.libelle as avant, s.libelle as apres from s join referentiel_viticole r using (code_inao)
        where (s.siqo, s.appellation, s.vignoble, s.libelle, s.couleur, s.cepage, s.type, s.code_negociant, s.nc8_moins_2l, s.nc8_2_10l,
               s.nc8_plus_10l, s.interpro_moins_2l, s.interpro_2_10l, s.interpro_plus_10l, s.categorie_accise)
              is distinct from
              (r.siqo, r.appellation, r.vignoble, r.libelle, r.couleur, r.cepage, r.type, r.code_negociant, r.nc8_moins_2l, r.nc8_2_10l,
               r.nc8_plus_10l, r.interpro_moins_2l, r.interpro_2_10l, r.interpro_plus_10l, r.categorie_accise)
        order by s.code_inao limit 5) x)
  ) into v;
  return v;
end;
$$;
revoke all on function public.apercu_referentiel() from public, anon;
grant execute on function public.apercu_referentiel() to authenticated;

-- Abandon : vide la table d'attente
create or replace function public.annuler_import_referentiel()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform _admin_referentiel();
  delete from referentiel_import;
end;
$$;
revoke all on function public.annuler_import_referentiel() from public, anon;
grant execute on function public.annuler_import_referentiel() to authenticated;
