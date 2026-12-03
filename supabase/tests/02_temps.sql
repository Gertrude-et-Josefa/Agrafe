\set ON_ERROR_STOP 0
-- Deux prestataires, chacun son espace
insert into auth.users (id,email) values
 ('11111111-1111-1111-1111-111111111111','a@test.fr'),
 ('22222222-2222-2222-2222-222222222222','b@test.fr');
set role authenticated;
set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';
select creer_espace('prestataire','Cabinet A') as esp_a \gset
insert into clients (espace_id, nom, distance_ar_km) values (:'esp_a', 'Domaine Test', 42) returning id as cli_a \gset
insert into projets (espace_id, client_id, nom) values (:'esp_a', :'cli_a', 'DRM') returning id as prj_a \gset
insert into etiquettes (espace_id, nom, compte_deplacement) values (:'esp_a', 'sur place', true) returning id as eti_a \gset

-- T1 : démarrer un chrono puis un second : le premier s'arrête
select demarrer_chrono(:'esp_a', :'cli_a', :'prj_a', 'appel') as t1 \gset
select demarrer_chrono(:'esp_a', :'cli_a', null, 'second') as t2 \gset
select 'T1 chronos en cours (attendu 1)' t, count(*) from temps where fin is null;
-- T2 : étiquette sur un temps
insert into temps_etiquettes (temps_id, etiquette_id, espace_id) values (:'t1', :'eti_a', :'esp_a');
select 'T2 étiquettes (attendu 1)' t, count(*) from temps_etiquettes;
-- T3 : facturé sans facturable refusé
update temps set facturable = false, facture = true where id = :'t1';
-- T4 : statut en masse
update temps set facture = true where id in (:'t1', :'t2');
select 'T4 facturés (attendu 2)' t, count(*) from temps where facture;

-- B crée son espace
set request.jwt.claim.sub = '22222222-2222-2222-2222-222222222222';
select creer_espace('prestataire','Cabinet B') as esp_b \gset
-- T5 : B ne voit rien de A
select 'T5 B voit clients (attendu 0)' t, count(*) from clients;
select 'T5 B voit temps (attendu 0)' t, count(*) from temps;
-- T6 : B ne peut pas créer dans l'espace de A
insert into clients (espace_id, nom) values (:'esp_a', 'intrus');
-- T7 : B ne peut pas rattacher le client de A à son propre temps
insert into temps (espace_id, client_id) values (:'esp_b', :'cli_a');
-- T8 : B ne peut pas démarrer de chrono chez A
select demarrer_chrono(:'esp_a');
-- T9 : B ne peut pas modifier les temps de A
update temps set note = 'piraté' where id = :'t1';
reset role;
select 'T9 note intacte (attendu appel)' t, note from temps where id = :'t1';
-- T10 : effacement définitif interdit
set role authenticated; set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';
delete from temps where id = :'t1';
reset role;
select 'T10 temps restants (attendu 2)' t, count(*) from temps;
select 'T11 journal temps' t, count(*) from journal where table_nom = 'temps';
