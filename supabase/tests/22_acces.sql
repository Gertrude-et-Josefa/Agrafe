\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('29292929-0000-0000-0000-000000000029','a1@test.fr'), ('29292929-0000-0000-0000-000000000030','a2@test.fr');
set role authenticated; set request.jwt.claim.sub = '29292929-0000-0000-0000-000000000029';
select creer_espace('prestataire','Cab A') as esp \gset
select creer_espace('prestataire','Autre A') as esp2 \gset
insert into clients (espace_id, nom) values (:'esp','Client A') returning id as cli \gset
insert into clients (espace_id, nom) values (:'esp','Client B') returning id as cli2 \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent A') returning id as ent \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli2', 'Ent B') returning id as ent2 \gset
insert into taches_catalogue (espace_id, nom) values (:'esp','DRM') returning id as cat \gset
insert into taches_catalogue (espace_id, nom) values (:'esp2','Ailleurs') returning id as cat2 \gset
insert into acces_clients (espace_id, client_id, entreprise_id, type, url, identifiant, catalogues) values (:'esp', :'cli', :'ent', 'Douane', 'https://douane.gouv.fr', 'FR123', array[:'cat']::uuid[]) returning id as a \gset
select 'A1 accès créé (attendu 1)' x, count(*) from acces_clients where id = :'a';
insert into acces_clients (espace_id, client_id, type, url) values (:'esp', :'cli', 'Faux', 'javascript:alert(1)');
select 'A2 refus ci-dessus attendu (adresse non https)' x;
insert into acces_clients (espace_id, client_id, entreprise_id, type, url) values (:'esp', :'cli', :'ent2', 'Douane', 'https://x.fr');
select 'A3 refus ci-dessus attendu (entreprise d''un autre client)' x;
insert into acces_clients (espace_id, client_id, type, url, catalogues) values (:'esp', :'cli', 'Douane', 'https://x.fr', array[:'cat2']::uuid[]);
select 'A4 refus ci-dessus attendu (catalogue d''un autre espace)' x;
update acces_clients set deleted_at = now() where id = :'a';
select 'A5 corbeille (attendu 1)' x, count(*) from acces_clients where id = :'a' and deleted_at is not null;
select 'A6 journal (attendu > 0)' x, count(*) from journal where table_nom = 'acces_clients';
set request.jwt.claim.sub = '29292929-0000-0000-0000-000000000030';
select 'A7 autre utilisateur ne voit rien (attendu 0)' x, count(*) from acces_clients;
insert into acces_clients (espace_id, client_id, type, url) values (:'esp', :'cli', 'Intrus', 'https://x.fr');
select 'A8 refus ci-dessus attendu (non membre)' x;
