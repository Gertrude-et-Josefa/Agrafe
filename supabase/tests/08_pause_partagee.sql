\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('88888888-8888-8888-8888-888888888888','h@test.fr'), ('99999999-9999-9999-9999-999999999999','i@test.fr');
set role authenticated;
set request.jwt.claim.sub = '88888888-8888-8888-8888-888888888888';
select creer_espace('prestataire','Cabinet P') as esp_p \gset
select demarrer_chrono(:'esp_p', null, null, 'Bilan') is not null as "P1 chrono démarré";
update temps set fin = now(), en_pause = true where fin is null;
select 'P2 pause visible (attendu 1)' t, count(*) from temps where en_pause;
update temps set en_pause = true, fin = null where en_pause;
select 'P3 pause sans fin refusée (attendu 1 ligne finie)' t, count(*) from temps where en_pause and fin is not null;
select demarrer_chrono(:'esp_p', null, null, 'Bilan') is not null as "P4 reprise";
select 'P5 pause levée au démarrage (attendu 0)' t, count(*) from temps where en_pause;
set request.jwt.claim.sub = '99999999-9999-9999-9999-999999999999';
select 'P6 autre personne ne voit rien (attendu 0)' t, count(*) from temps;
reset role;
