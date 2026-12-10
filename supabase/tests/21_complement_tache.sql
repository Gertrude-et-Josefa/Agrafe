\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('28282828-0000-0000-0000-000000000028','k1@test.fr'), ('28282828-0000-0000-0000-000000000029','k2@test.fr');
set role authenticated; set request.jwt.claim.sub = '28282828-0000-0000-0000-000000000028';
select creer_espace('prestataire','Cab K') as esp \gset
insert into taches (espace_id, nom) values (:'esp','DAE') returning id as t \gset
update taches set complement = 'lot 12, export Belgique' where id = :'t';
select 'K1 complément (attendu lot 12, export Belgique)' x, complement from taches where id = :'t';
set request.jwt.claim.sub = '28282828-0000-0000-0000-000000000029';
update taches set complement = 'Intrus' where id = :'t';
reset role;
select 'K2 non membre sans effet' x, complement from taches where id = :'t';
