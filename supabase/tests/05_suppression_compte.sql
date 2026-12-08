\set ON_ERROR_STOP 0
-- Chacun peut demander (et annuler) la suppression de son propre compte, pas celle d'un autre.
insert into auth.users (id,email) values ('66666666-6666-6666-6666-666666666666','f@test.fr'), ('77777777-7777-7777-7777-777777777777','g@test.fr');
set role authenticated;
set request.jwt.claim.sub = '66666666-6666-6666-6666-666666666666';
update profils set suppression_demandee_le = now() where id = '66666666-6666-6666-6666-666666666666';
select 'S1 demande enregistrée (attendu 1)' t, count(*) from profils where suppression_demandee_le is not null;
update profils set suppression_demandee_le = now() where id = '77777777-7777-7777-7777-777777777777';
set request.jwt.claim.sub = '77777777-7777-7777-7777-777777777777';
select 'S2 autre compte intact (attendu 0)' t, count(*) from profils where id = '77777777-7777-7777-7777-777777777777' and suppression_demandee_le is not null;
reset role;
