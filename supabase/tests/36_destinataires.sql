\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('43434343-0000-0000-0000-000000000043','d1@test.fr'), ('43434343-0000-0000-0000-000000000044','d2@test.fr');
set role authenticated; set request.jwt.claim.sub = '43434343-0000-0000-0000-000000000043';
select creer_espace('prestataire','Cab D') as esp \gset
insert into clients (espace_id, nom) values (:'esp', 'Client A') returning id as cl \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cl', 'Domaine A') returning id as en1 \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cl', 'Domaine B') returning id as en2 \gset
insert into destinataires (espace_id, nom, tva, accise, entrepot, statut) values (:'esp', 'Négoce Test', 'FR00123456789', 'FR012345E1234', 'FR012345E5678', 'Entrepositaire agréé') returning id as de \gset
insert into destinataires_entreprises (espace_id, destinataire_id, entreprise_id) values (:'esp', :'de', :'en1'), (:'esp', :'de', :'en2');
select 'R1 un destinataire, deux entreprises (attendu 2)' x, count(*) from destinataires_entreprises where destinataire_id = :'de';
insert into destinataires_entreprises (espace_id, destinataire_id, entreprise_id) values (:'esp', :'de', :'en1');
select 'R2 refus ci-dessus attendu (doublon)' x;
update organismes set tva = 'FR11' where false;
insert into organismes (espace_id, nom, type, tva) values (:'esp', 'Transports Test', 'Transporteur', 'FR99999999999') returning tva as tva \gset
select 'R3 TVA transporteur' x, :'tva';
update destinataires_entreprises set deleted_at = now() where entreprise_id = :'en2';
select 'R4 retiré d''une entreprise, gardé dans l''annuaire (attendu 1, 1)' x,
  (select count(*) from destinataires_entreprises where destinataire_id = :'de' and deleted_at is null), (select count(*) from destinataires where id = :'de');
set request.jwt.claim.sub = '43434343-0000-0000-0000-000000000044';
select 'R5 invisible hors de l''espace (attendu 0)' x, count(*) from destinataires;
select creer_espace('prestataire','Cab E') as esp2 \gset
insert into destinataires_entreprises (espace_id, destinataire_id, entreprise_id) values (:'esp2', :'de', :'en1');
select 'R6 refus ci-dessus attendu (autre espace)' x;
reset role;
select 'R7 journal' x, count(*) > 0 from journal where table_nom = 'destinataires';
