\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('aaaaaaaa-0000-0000-0000-000000000001','j@test.fr');
set role authenticated;
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-000000000001';
select creer_espace('prestataire','Cabinet J') as esp \gset
insert into clients (espace_id, nom) values (:'esp', 'Client 1') returning id as c1 \gset
insert into clients (espace_id, nom) values (:'esp', 'Client 2') returning id as c2 \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'c1', 'SARL') returning id as e1 \gset
update clients set entreprise_defaut_id = :'e1' where id = :'c1';
select 'D1 défaut posé (attendu 1)' t, count(*) from clients where entreprise_defaut_id = :'e1';
-- D2 : entreprise d'un autre client refusée (erreur attendue)
update clients set entreprise_defaut_id = :'e1' where id = :'c2';
select 'D3 client 2 sans défaut (attendu 1)' t, count(*) from clients where id = :'c2' and entreprise_defaut_id is null;
reset role;
