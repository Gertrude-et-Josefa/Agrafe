\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('45454545-0000-0000-0000-000000000045','e@test.fr'), ('45454545-0000-0000-0000-000000000046','x@test.fr');
set role authenticated; set request.jwt.claim.sub = '45454545-0000-0000-0000-000000000045';
select creer_espace('prestataire','Cab E') as esp \gset
insert into clients (espace_id, nom) values (:'esp', 'Cl') returning id as cl \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cl', 'SARL') returning id as en \gset
insert into entrepots (espace_id, entreprise_id, accise, adresse) values (:'esp', :'en', 'FRLR000014084', 'De Pichenouille, Maury') returning id as ep \gset
update entrepots set deleted_at = now() where id = :'ep';
select 'E1 entrepôt créé puis mis à la corbeille (attendu 1 | 1)' x, count(*), count(deleted_at) from entrepots where entreprise_id = :'en';
select 'E2 journal (attendu >= 2)' x, count(*) from journal where table_nom = 'entrepots';
set request.jwt.claim.sub = '45454545-0000-0000-0000-000000000046';
select 'E3 autre compte ne voit rien (attendu 0)' x, count(*) from entrepots where entreprise_id = :'en';
insert into entrepots (espace_id, entreprise_id, accise) values (:'esp', :'en', 'X');
select 'E4 autre compte ne peut pas ajouter (erreur ci-dessus attendue)' x;
reset role;
