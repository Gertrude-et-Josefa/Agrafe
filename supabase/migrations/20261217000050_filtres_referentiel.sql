-- =====================================================================
-- Agrafe : migration 50
-- Filtres sur le référentiel viticole :
--   * valeurs_referentiel() : listes des SIQO, vignobles, couleurs et types
--   * filtrer_referentiel(...) : lignes (cépages compris) selon texte et filtres,
--     pour choisir soi-même le produit correspondant. Codes du pack seulement
--     si l'espace a le pack du vignoble (comme chercher_referentiel).
-- Rejouable, uniquement des ajouts.
-- =====================================================================

create or replace function public.valeurs_referentiel()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'siqo', (select coalesce(jsonb_agg(v order by v), '[]') from (select distinct siqo v from referentiel_viticole where coalesce(siqo, '') <> '') x),
    'vignoble', (select coalesce(jsonb_agg(v order by v), '[]') from (select distinct vignoble v from referentiel_viticole where coalesce(vignoble, '') <> '') x),
    'couleur', (select coalesce(jsonb_agg(v order by v), '[]') from (select distinct couleur v from referentiel_viticole where coalesce(couleur, '') <> '') x),
    'type', (select coalesce(jsonb_agg(v order by v), '[]') from (select distinct type v from referentiel_viticole where coalesce(type, '') <> '') x)
  )
$$;

create or replace function public.filtrer_referentiel(p_espace uuid, p_texte text, p_siqo text, p_vignoble text, p_couleur text, p_type text, p_limite integer default 60)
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
  v_vignobles := _vignobles_espace(p_espace);
  return query
    select _ligne_referentiel(r, v_vignobles) from referentiel_viticole r
    where (nullif(p_siqo, '') is null or r.siqo = p_siqo)
      and (nullif(p_vignoble, '') is null or r.vignoble = p_vignoble)
      and (nullif(p_couleur, '') is null or r.couleur = p_couleur)
      and (nullif(p_type, '') is null or r.type = p_type)
      and (v_code = '' or r.code_inao like v_code || '%' or (cardinality(v_mots) > 0 and r.mots @> v_mots))
    order by r.appellation, r.code_inao
    limit least(greatest(coalesce(p_limite, 60), 1), 200);
end;
$$;

revoke all on function public.valeurs_referentiel() from public, anon;
revoke all on function public.filtrer_referentiel(uuid, text, text, text, text, text, integer) from public, anon;
grant execute on function public.valeurs_referentiel() to authenticated;
grant execute on function public.filtrer_referentiel(uuid, text, text, text, text, text, integer) to authenticated;
