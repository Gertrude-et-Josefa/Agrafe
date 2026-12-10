\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('27272727-0000-0000-0000-000000000027','r1@test.fr'), ('27272727-0000-0000-0000-000000000028','r2@test.fr');
set role authenticated; set request.jwt.claim.sub = '27272727-0000-0000-0000-000000000027';
select creer_espace('prestataire','Cab R') as esp \gset
insert into clients (espace_id, nom, role) values (:'esp','Client R', 'Gérant') returning id as cli \gset
update clients set role = 'Fils' where id = :'cli';
select 'R1 rôle enregistré (attendu Fils)' t, role from clients where id = :'cli';
set request.jwt.claim.sub = '27272727-0000-0000-0000-000000000028';
update clients set role = 'Intrus' where id = :'cli';
reset role;
select 'R2 non membre sans effet (attendu Fils)' t, role from clients where id = :'cli';
