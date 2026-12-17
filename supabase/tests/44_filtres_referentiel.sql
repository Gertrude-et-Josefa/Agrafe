\set ON_ERROR_STOP 0
set role authenticated; set request.jwt.claim.sub = '41414141-0000-0000-0000-000000000041';
select 'F1 listes' x, jsonb_array_length(v->'siqo') siqo, jsonb_array_length(v->'vignoble') vignobles, v->'couleur' couleurs from valeurs_referentiel() v;
select 'F2 VSIG blanc' x, r->>'code_inao', r->>'libelle' from filtrer_referentiel((select id from espaces where nom='Cab P'), 'sans ig blanc', null, null, 'Blanc', null, 5) r;
select 'F3 filtre seul (Roussillon, rosé)' x, count(*) from filtrer_referentiel((select id from espaces where nom='Cab P'), '', null, 'Roussillon', 'Rosé', null, 200) r;
set request.jwt.claim.sub = '41414141-0000-0000-0000-000000000042';
select 'F4 autre compte refusé (erreur attendue)' x, count(*) from filtrer_referentiel((select id from espaces where nom='Cab P'), 'x', null, null, null, null);
reset role;
