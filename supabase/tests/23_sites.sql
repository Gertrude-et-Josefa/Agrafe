\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('30303030-0000-0000-0000-000000000030','s1@test.fr'), ('30303030-0000-0000-0000-000000000031','s2@test.fr');
set role authenticated; set request.jwt.claim.sub = '30303030-0000-0000-0000-000000000030';
select creer_espace('prestataire','Cab S') as esp \gset
select creer_espace('prestataire','Autre S') as esp2 \gset
insert into clients (espace_id, nom) values (:'esp','Client S') returning id as cli \gset
insert into taches_catalogue (espace_id, nom) values (:'esp','DRM') returning id as cat \gset
insert into sites (espace_id, type, url, catalogues) values (:'esp','Douane','https://douane.gouv.fr', array[:'cat']::uuid[]) returning id as site \gset
insert into sites (espace_id, type, url) values (:'esp2','Ailleurs','https://x.fr') returning id as site2 \gset
insert into acces_clients (espace_id, client_id, site_id, identifiant) values (:'esp', :'cli', :'site', 'FR123') returning id as a \gset
select 'S1 accès par site (attendu 1, null, null)' x, count(*), max(type), max(url) from acces_clients where id = :'a';
insert into acces_clients (espace_id, client_id, identifiant) values (:'esp', :'cli', 'X');
select 'S2 refus ci-dessus attendu (ni site ni lien)' x;
insert into acces_clients (espace_id, client_id, site_id) values (:'esp', :'cli', :'site2');
select 'S3 refus ci-dessus attendu (site d''un autre espace)' x;
insert into sites (espace_id, type, url) values (:'esp','Faux','ftp://x');
select 'S4 refus ci-dessus attendu (adresse)' x;
insert into acces_clients (espace_id, client_id, type, url) values (:'esp', :'cli', 'Logiciel', 'https://logiciel.fr');
select 'S5 lien libre toujours possible (attendu 1)' x, count(*) from acces_clients where type = 'Logiciel';
update sites set deleted_at = now() where id = :'site';
select 'S6 corbeille site (attendu 1)' x, count(*) from sites where id = :'site' and deleted_at is not null;
set request.jwt.claim.sub = '30303030-0000-0000-0000-000000000031';
select 'S7 autre utilisateur ne voit rien (attendu 0)' x, count(*) from sites;
insert into sites (espace_id, type, url) values (:'esp','Intrus','https://x.fr');
select 'S8 refus ci-dessus attendu (non membre)' x;
