\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('42424242-0000-0000-0000-000000000042','c@test.fr');
set role authenticated; set request.jwt.claim.sub = '42424242-0000-0000-0000-000000000042';
select creer_espace('prestataire','Cab C') as esp \gset
insert into contacts (espace_id, prenom, nom) values (:'esp', 'Morgane', null);
insert into contacts (espace_id, prenom, nom) values (:'esp', null, 'Delvin');
select 'C1 prénom seul et nom seul acceptés (attendu 2)' x, count(*) from contacts where espace_id = :'esp';
insert into contacts (espace_id, prenom, nom) values (:'esp', ' ', '');
select 'C2 ni prénom ni nom refusé (erreur ci-dessus attendue, toujours 2)' x, count(*) from contacts where espace_id = :'esp';
reset role;
select 'C3 contraintes de contrôle sur contacts' x, string_agg(conname, ', ') from pg_constraint where conrelid = 'public.contacts'::regclass and contype = 'c';
