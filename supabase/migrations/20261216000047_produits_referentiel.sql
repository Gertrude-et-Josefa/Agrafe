-- =====================================================================
-- Agrafe : migration 47
-- Produits des clients rattachés au référentiel viticole par le code INAO.
--   * produits.code_inao : la ligne du référentiel ; libelle_declaration : le
--     libellé lu dans la déclaration (pour comparer avec le référentiel).
--   * Recherche dans le référentiel pour tous les membres d'un espace :
--     par codes, par code ou libellé sans cépage, cépages d'un produit,
--     libellés les plus proches. Les codes du pack (NC8, interpro, négociant,
--     catégorie d'accise) ne sont rendus que si l'espace a le pack du vignoble.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.produits add column if not exists code_inao text;
alter table public.produits add column if not exists libelle_declaration text;

-- Mots d'un libellé, sans accents ni petits mots, abréviations des douanes dépliées
-- (« COTES CATALANES RG SYRAH N » → {cotes, catalanes, rouge, syrah, noir} ; « VSIG » → « sans ig »)
create or replace function public._mots_libelle(p text)
returns text[]
language sql
immutable
as $$
  select coalesce(array_agg(distinct m order by m), '{}')
  from (
    select case w when 'rg' then 'rouge' when 'bl' then 'blanc' when 'rs' then 'rose' when 'n' then 'noir'
                  when 'b' then 'blanc' when 'g' then 'gris' when 'rs' then 'rose' when 'vdn' then 'naturel' else w end as m
    from regexp_split_to_table(
      regexp_replace(regexp_replace(lower(translate(coalesce(p, ''),
        'ÀÂÄÁÃÇÉÈÊËÍÌÎÏÑÓÒÔÖÕÚÙÛÜÝàâäáãçéèêëíìîïñóòôöõúùûüýÿ',
        'AAAAACEEEEIIIINOOOOOUUUUYaaaaaceeeeiiiinooooouuuuyy')), '[^a-z0-9]+', ' ', 'g'), '\mvsig\M', 'sans ig', 'g'), ' ') w
  ) x
  where length(m) > 1 and m not in ('de', 'du', 'des', 'la', 'le', 'les', 'aop', 'aoc', 'igp', 'et', 'en', 'ou', 'sur', 'vin', 'vins')
$$;

alter table public.referentiel_viticole add column if not exists mots text[] generated always as (public._mots_libelle(libelle)) stored;
create index if not exists referentiel_mots on public.referentiel_viticole using gin (mots);
create index if not exists referentiel_base on public.referentiel_viticole (siqo, appellation, couleur, type);

-- Vignobles dont l'espace a le pack
create or replace function public._vignobles_espace(p_espace uuid)
returns text[]
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(array_agg(distinct v), '{}')
  from espaces e join packs p on p.code = any(e.packs) cross join unnest(p.vignobles) v
  where e.id = p_espace
$$;

-- Une ligne du référentiel, avec les codes du pack seulement si l'espace l'a
create or replace function public._ligne_referentiel(r public.referentiel_viticole, p_vignobles text[])
returns jsonb
language sql
immutable
as $$
  select jsonb_build_object('code_inao', r.code_inao, 'siqo', r.siqo, 'appellation', r.appellation, 'vignoble', r.vignoble,
                            'libelle', r.libelle, 'couleur', r.couleur, 'cepage', r.cepage, 'type', r.type)
    || case when r.vignoble = any(p_vignobles) then
         jsonb_build_object('code_negociant', r.code_negociant, 'nc8_moins_2l', r.nc8_moins_2l, 'nc8_2_10l', r.nc8_2_10l,
                            'nc8_plus_10l', r.nc8_plus_10l, 'interpro_moins_2l', r.interpro_moins_2l, 'interpro_2_10l', r.interpro_2_10l,
                            'interpro_plus_10l', r.interpro_plus_10l, 'categorie_accise', r.categorie_accise)
       else '{}'::jsonb end
$$;

create or replace function public._verifier_membre(p_espace uuid)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and not est_membre(p_espace) then
    raise exception 'Espace inconnu';
  end if;
end;
$$;

-- Lignes du référentiel pour des codes INAO
create or replace function public.referentiel_codes(p_espace uuid, p_codes text[])
returns setof jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_vignobles text[];
begin
  perform _verifier_membre(p_espace);
  v_vignobles := _vignobles_espace(p_espace);
  return query
    select _ligne_referentiel(r, v_vignobles) from referentiel_viticole r
    where r.code_inao = any(select upper(regexp_replace(trim(c), '\s+', ' ', 'g')) from unnest(p_codes) c);
end;
$$;

-- Saisie : produits sans cépage dont le code commence par le texte ou dont le libellé contient tous ses mots
-- (un code complet avec cépage est aussi rendu tel quel)
create or replace function public.chercher_referentiel(p_espace uuid, p_texte text)
returns setof jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_vignobles text[];
  v_code text := upper(regexp_replace(trim(coalesce(p_texte, '')), '\s+', ' ', 'g'));
  v_mots text[] := _mots_libelle(p_texte);
begin
  perform _verifier_membre(p_espace);
  if length(v_code) < 2 then return; end if;
  v_vignobles := _vignobles_espace(p_espace);
  return query
    select _ligne_referentiel(r, v_vignobles) from referentiel_viticole r
    where r.code_inao = v_code
       or ((r.cepage is null or r.cepage in ('', 'N/A'))
           and (r.code_inao like v_code || '%' or (cardinality(v_mots) > 0 and r.mots @> v_mots)))
    order by (r.code_inao = v_code) desc, length(r.libelle), r.libelle
    limit 40;
end;
$$;

-- Cépages possibles d'un produit sans cépage : même SIQO, appellation, couleur et type
create or replace function public.cepages_referentiel(p_espace uuid, p_code text)
returns setof jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_vignobles text[];
  b referentiel_viticole;
begin
  perform _verifier_membre(p_espace);
  select * into b from referentiel_viticole where code_inao = upper(trim(p_code));
  if not found then return; end if;
  v_vignobles := _vignobles_espace(p_espace);
  return query
    select _ligne_referentiel(r, v_vignobles) from referentiel_viticole r
    where r.siqo is not distinct from b.siqo and r.appellation is not distinct from b.appellation
      and r.couleur is not distinct from b.couleur and r.type is not distinct from b.type
      and r.cepage is not null and r.cepage not in ('', 'N/A') and r.code_inao <> b.code_inao
    order by r.cepage = 'Multi CPG', r.cepage;
end;
$$;

-- Déclaration : lignes du référentiel les plus proches d'un libellé lu, avec leur score (0 à 1)
create or replace function public.proches_referentiel(p_espace uuid, p_libelle text, p_limite integer default 5)
returns setof jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_vignobles text[];
  v_mots text[] := _mots_libelle(p_libelle);
begin
  perform _verifier_membre(p_espace);
  if cardinality(v_mots) = 0 then return; end if;
  v_vignobles := _vignobles_espace(p_espace);
  return query
    select _ligne_referentiel(r, v_vignobles) || jsonb_build_object('score', round(s.score, 3))
    from referentiel_viticole r
    cross join lateral (
      select (select count(*) from unnest(r.mots) m where m = any(v_mots))::numeric
             / greatest(1, (select count(distinct m) from unnest(r.mots || v_mots) m)) as score
    ) s
    where r.mots && v_mots
    order by s.score desc, length(r.libelle)
    limit least(greatest(coalesce(p_limite, 5), 1), 20);
end;
$$;

-- Score de ressemblance entre deux libellés (même calcul, pour la relecture d'une déclaration)
create or replace function public.ressemblance_libelles(p_a text, p_b text)
returns numeric
language sql
immutable
as $$
  select case when cardinality(a) = 0 or cardinality(b) = 0 then 0
         else round((select count(*) from unnest(a) m where m = any(b))::numeric
                    / greatest(1, (select count(distinct m) from unnest(a || b) m)), 3) end
  from (select public._mots_libelle(p_a) a, public._mots_libelle(p_b) b) x
$$;

revoke all on function public.referentiel_codes(uuid, text[]) from public, anon;
revoke all on function public.chercher_referentiel(uuid, text) from public, anon;
revoke all on function public.cepages_referentiel(uuid, text) from public, anon;
revoke all on function public.proches_referentiel(uuid, text, integer) from public, anon;
grant execute on function public.referentiel_codes(uuid, text[]) to authenticated;
grant execute on function public.chercher_referentiel(uuid, text) to authenticated;
grant execute on function public.cepages_referentiel(uuid, text) to authenticated;
grant execute on function public.proches_referentiel(uuid, text, integer) to authenticated;
grant execute on function public.ressemblance_libelles(text, text) to authenticated;

-- Produits déjà saisis : rattachés au référentiel quand leur code y figure
update public.produits p set code_inao = r.code_inao
  from public.referentiel_viticole r
 where p.code_inao is null and r.code_inao = upper(regexp_replace(trim(p.code_produit), '\s+', ' ', 'g'));
