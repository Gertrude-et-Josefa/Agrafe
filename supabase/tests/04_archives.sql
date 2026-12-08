\set ON_ERROR_STOP 0
-- Archiver, désarchiver et supprimer un client, par un membre ; jamais par un autre espace.
insert into auth.users (id,email) values ('44444444-4444-4444-4444-444444444444','d@test.fr'), ('55555555-5555-5555-5555-555555555555','e@test.fr');
set role authenticated;
set request.jwt.claim.sub = '44444444-4444-4444-4444-444444444444';
select creer_espace('prestataire','Cabinet D') as esp_d \gset
insert into clients (espace_id, nom) values (:'esp_d', 'Client archivable') returning id as cli \gset
update clients set archived_at = now() where id = :'cli';
select 'A1 archivé (attendu 1)' t, count(*) from clients where id = :'cli' and archived_at is not null;
update clients set archived_at = null where id = :'cli';
select 'A2 désarchivé (attendu 1)' t, count(*) from clients where id = :'cli' and archived_at is null;
set request.jwt.claim.sub = '55555555-5555-5555-5555-555555555555';
update clients set archived_at = now() where id = :'cli';
select 'A3 autre espace ne voit rien (attendu 0)' t, count(*) from clients where id = :'cli';
set request.jwt.claim.sub = '44444444-4444-4444-4444-444444444444';
select 'A4 toujours actif (attendu 1)' t, count(*) from clients where id = :'cli' and archived_at is null;
update clients set deleted_at = now() where id = :'cli';
delete from clients where id = :'cli';
select 'A5 en corbeille, pas effacé (attendu 1)' t, count(*) from clients where id = :'cli' and deleted_at is not null;
reset role;
