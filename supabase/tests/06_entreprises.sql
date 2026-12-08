\set ON_ERROR_STOP 0
-- Entreprises : créées par un membre, invisibles d'un autre espace, cohérentes avec le client du temps.
insert into auth.users (id,email) values ('88888888-8888-8888-8888-888888888888','h@test.fr'), ('99999999-9999-9999-9999-999999999999','i@test.fr');
set role authenticated;
set request.jwt.claim.sub = '88888888-8888-8888-8888-888888888888';
select creer_espace('prestataire','Cabinet H') as esp_h \gset
insert into clients (espace_id, nom) values (:'esp_h', 'Domaine A') returning id as cli_a \gset
insert into clients (espace_id, nom) values (:'esp_h', 'Domaine B') returning id as cli_b \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp_h', :'cli_a', 'SARL A') returning id as ent_a \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp_h', :'cli_a', 'SCEA A');
select 'E1 deux entreprises (attendu 2)' t, count(*) from entreprises where client_id = :'cli_a';
insert into temps (espace_id, client_id, entreprise_id, debut, fin) values (:'esp_h', :'cli_a', :'ent_a', now() - interval '1 hour', now());
select 'E2 temps rattaché (attendu 1)' t, count(*) from temps where entreprise_id = :'ent_a';
-- E3 : entreprise d'un autre client refusée (erreur attendue)
insert into temps (espace_id, client_id, entreprise_id, debut, fin) values (:'esp_h', :'cli_b', :'ent_a', now() - interval '1 hour', now());
set request.jwt.claim.sub = '99999999-9999-9999-9999-999999999999';
select 'E4 autre espace ne voit rien (attendu 0)' t, count(*) from entreprises;
reset role;
