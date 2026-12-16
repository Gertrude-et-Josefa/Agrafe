\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('46464646-0000-0000-0000-000000000046','s@test.fr'),('46464646-0000-0000-0000-000000000047','t@test.fr');
set role authenticated; set request.jwt.claim.sub = '46464646-0000-0000-0000-000000000046';
select creer_espace('prestataire','Cab Sites') as esp \gset
insert into sites (espace_id, type, url) values (:'esp', 'Douane', 'https://douane.example') returning id as douane \gset
insert into sites (espace_id, type, url, parent_id) values (:'esp', 'Ciel', 'https://ciel.example', :'douane') returning id as ciel \gset
select 'S1 site secondaire (attendu Douane)' x, (select type from sites where id = (select parent_id from sites where id = :'ciel'));
insert into sites (espace_id, type, url, parent_id) values (:'esp', 'Sous-Ciel', 'https://x.example', :'ciel');
select 'S2 refus ci-dessus attendu (un seul niveau)' x;
update sites set parent_id = :'ciel' where id = :'douane';
select 'S3 refus ci-dessus attendu (principal avec secondaires)' x;
update sites set parent_id = id where id = :'ciel';
select 'S4 refus ci-dessus attendu (lui-même)' x;
update sites set parent_id = null where id = :'ciel';
select 'S5 détaché (attendu vide)' x, parent_id from sites where id = :'ciel';
set request.jwt.claim.sub = '46464646-0000-0000-0000-000000000047';
select creer_espace('prestataire','Autre') as esp2 \gset
insert into sites (espace_id, type, url, parent_id) values (:'esp2', 'Gamma', 'https://g.example', :'douane');
select 'S6 refus ci-dessus attendu (autre espace)' x;
reset role;
