\set ON_ERROR_STOP 0
set role authenticated; set request.jwt.claim.sub = '45454545-0000-0000-0000-000000000045';
select id as esp from espaces where nom = 'Cab E' \gset
select id as en from entreprises where espace_id = :'esp' limit 1 \gset
select 'D1 sous-entrepôt existant rattaché au principal' x, s.accise, p.principal, p.type from entrepots s join entrepots p on p.id = s.parent_id where s.entreprise_id = :'en';
insert into entrepots (espace_id, entreprise_id, type, accise, libelle) values (:'esp', :'en', 'accise', 'FR100000E1651', 'VI BOX') returning id as acc \gset
insert into entrepots (espace_id, entreprise_id, type, parent_id, accise, libelle) values (:'esp', :'en', 'sous_entrepot', :'acc', 'FR021004E2407', 'Stockage');
select 'D2 second n° d''accise avec son sous-entrepôt (attendu 1)' x, count(*) from entrepots where parent_id = :'acc';
insert into entrepots (espace_id, entreprise_id, type, parent_id) values (:'esp', :'en', 'accise', :'acc');
select 'D3 accise sous accise refusé (erreur ci-dessus)' x;
insert into entrepots (espace_id, entreprise_id, type, principal) values (:'esp', :'en', 'accise', true);
select 'D4 deux principaux refusés (erreur ci-dessus)' x;
reset role;
