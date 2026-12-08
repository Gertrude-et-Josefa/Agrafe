\set ON_ERROR_STOP 0
-- Un temps facturable peut être payé sans être facturé ; jamais payé s'il est non facturable.
insert into auth.users (id,email) values ('33333333-3333-3333-3333-333333333333','c@test.fr');
set role authenticated;
set request.jwt.claim.sub = '33333333-3333-3333-3333-333333333333';
select creer_espace('prestataire','Cabinet C') as esp_c \gset
insert into temps (espace_id, debut, fin) values (:'esp_c', now() - interval '1 hour', now()) returning id as t \gset
-- P1 : facturable, non facturé, payé : accepté
update temps set paye = true, facture = false where id = :'t';
select 'P1 payé sans facture (attendu 1)' t, count(*) from temps where id = :'t' and paye and not facture;
-- P2 : non facturable et payé : refusé (erreur attendue)
update temps set facturable = false where id = :'t';
select 'P2 toujours facturable (attendu 1)' t, count(*) from temps where id = :'t' and facturable;
-- P3 : passer non facturable en retirant facturé et payé : accepté
update temps set facturable = false, facture = false, paye = false where id = :'t';
select 'P3 non facturable (attendu 1)' t, count(*) from temps where id = :'t' and not facturable;
reset role;
