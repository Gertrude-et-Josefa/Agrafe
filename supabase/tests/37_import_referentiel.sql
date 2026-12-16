\set ON_ERROR_STOP 0
-- I1 : une ligne déjà présente (ancienne casse), une ligne absente du fichier
insert into referentiel_viticole (code_inao, siqo, appellation, libelle) values ('3B665', 'IGP', 'COTE VERMEILLE', 'COTE VERMEILLE BLANC'), ('ZZZ', 'AOP', 'Ancien', 'Ancien produit');
\copy referentiel_import from '/tmp/ref.csv' with (format csv, header true)
insert into referentiel_import (code_inao, libelle) values ('', 'sans code');
select 'I1 premier import (attendu ajoutees 57345, mises_a_jour 1, absentes 1, rejetees 1)' x, appliquer_referentiel();
select 'I2 casse et accise' x, appellation, libelle, categorie_accise, code_negociant, interpro_moins_2l from referentiel_viticole where code_inao in ('3B665', '1B180N', '3B001M53') order by code_inao;
select 'I3 table d''attente vidée (attendu 0)' x, count(*) from referentiel_import;
\copy referentiel_import from '/tmp/ref.csv' with (format csv, header true)
select 'I4 rejouable (attendu ajoutees 0, mises_a_jour 57346)' x, appliquer_referentiel();
select 'I5 ancienne ligne gardée (attendu 1)' x, count(*) from referentiel_viticole where code_inao = 'ZZZ';
insert into auth.users (id,email) values ('44444444-0000-0000-0000-000000000044','x@test.fr');
set role authenticated; set request.jwt.claim.sub = '44444444-0000-0000-0000-000000000044';
select appliquer_referentiel();
select 'I6 refus ci-dessus attendu (pas administratrice)' x;
select count(*) from referentiel_import;
select 'I7 refus ci-dessus attendu (table d''attente invisible)' x;
reset role;
