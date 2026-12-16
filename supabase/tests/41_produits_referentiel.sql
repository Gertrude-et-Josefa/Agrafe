\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('41414141-0000-0000-0000-000000000041','p@test.fr'), ('41414141-0000-0000-0000-000000000042','autre@test.fr');
set role authenticated; set request.jwt.claim.sub = '41414141-0000-0000-0000-000000000041';
select creer_espace('prestataire','Cab P') as esp \gset
reset role;
select 'P0 mots' x, _mots_libelle('COTES CATALANES RG SYRAH N');
select 'P1 ressemblance DR/référentiel (attendu 1)' x, ressemblance_libelles('COTES CATALANES RG SYRAH N', 'Côtes Catalanes rouge Syrah noir');
set role authenticated; set request.jwt.claim.sub = '41414141-0000-0000-0000-000000000041';
select 'P2 codes sans pack : pas de NC8 (attendu 3R664 AI | t)' x, r->>'code_inao', (r->'nc8_moins_2l') is null from referentiel_codes(:'esp', array['3r664  ai']) r;
reset role; update espaces set packs = '{66}' where id = :'esp';
set role authenticated; set request.jwt.claim.sub = '41414141-0000-0000-0000-000000000041';
select 'P3 avec pack 66 : NC8 présent (attendu f)' x, (r->'nc8_moins_2l') is null from referentiel_codes(:'esp', array['3R664 AI']) r;
select 'P4 recherche libellé sans cépage' x, r->>'code_inao', r->>'libelle' from chercher_referentiel(:'esp', 'cotes catalanes rouge') r limit 3;
select 'P5 recherche par code' x, r->>'code_inao', r->>'libelle' from chercher_referentiel(:'esp', '3R664') r limit 3;
select 'P6 cépages de 3R664 (nombre > 10)' x, count(*), min(r->>'cepage') from cepages_referentiel(:'esp', '3R664') r;
select 'P7 plus proche de VSIG BL KT-XARELL' x, r->>'code_inao', r->>'libelle', r->>'score' from proches_referentiel(:'esp', 'VSIG BL KT-XARELL', 3) r;
select 'P8 plus proche de COTES CATALANES RS' x, r->>'code_inao', r->>'libelle', r->>'score' from proches_referentiel(:'esp', 'COTES CATALANES RS', 2) r;
\timing on
select 'P9 temps' x, count(*) from proches_referentiel(:'esp', 'COTES CATALANES BL MACABEU B', 5);
\timing off
set request.jwt.claim.sub = '41414141-0000-0000-0000-000000000042';
select 'P10 autre compte refusé (erreur attendue)' x, count(*) from referentiel_codes(:'esp', array['3R664 AI']);
reset role;
