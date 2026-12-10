\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('24242424-0000-0000-0000-000000000024','v1@test.fr'), ('24242424-0000-0000-0000-000000000025','v2@test.fr');
set role authenticated; set request.jwt.claim.sub = '24242424-0000-0000-0000-000000000024';
select creer_espace('prestataire','Cab V') as esp \gset
select creer_espace('prestataire','Autre V') as esp2 \gset
insert into taches_catalogue (espace_id, nom, verification) values (:'esp','DRM', true) returning id as cat \gset
insert into taches_catalogue (espace_id, nom) values (:'esp','Bilan') returning id as cat2 \gset
insert into taches_catalogue (espace_id, nom) values (:'esp2','Ailleurs') returning id as cat3 \gset
insert into points_controle (espace_id, catalogue_id, libelle, ordre) values (:'esp', :'cat', 'Stocks rapprochés', 0) returning id as p1 \gset
insert into points_controle (espace_id, catalogue_id, libelle, ordre) values (:'esp', :'cat2', 'Autre point', 0) returning id as p2 \gset
insert into taches (espace_id, catalogue_id, nom) values (:'esp', :'cat', 'DRM novembre') returning id as t1 \gset
insert into controles_taches (espace_id, tache_id, point_id) values (:'esp', :'t1', :'p1');
select 'V1 coché (attendu 1, true, coche_par rempli)' t, count(*), bool_and(coche), bool_and(coche_par is not null) from controles_taches where tache_id = :'t1';
update controles_taches set coche = false where tache_id = :'t1' and point_id = :'p1';
select 'V2 décoché (attendu false)' t, coche from controles_taches where tache_id = :'t1';
insert into controles_taches (espace_id, tache_id, point_id) values (:'esp', :'t1', :'p2');
select 'V3 refus ci-dessus attendu (point d''une autre tâche)' t;
insert into points_controle (espace_id, catalogue_id, libelle) values (:'esp', :'cat3', 'Faux');
select 'V4 refus ci-dessus attendu (catalogue d''un autre espace)' t;
insert into points_controle (espace_id, catalogue_id, libelle) values (:'esp', :'cat', '  ');
select 'V5 refus ci-dessus attendu (libellé vide)' t;
insert into controles_taches (espace_id, tache_id, point_id) values (:'esp', :'t1', :'p1');
select 'V6 refus ci-dessus attendu (doublon)' t;
update points_controle set deleted_at = now() where id = :'p1';
select 'V7 corbeille (attendu 1 ligne, deleted)' t, count(*) from points_controle where id = :'p1' and deleted_at is not null;
select 'V8 journal (attendu > 0)' t, count(*) from journal where table_nom in ('points_controle','controles_taches');
set request.jwt.claim.sub = '24242424-0000-0000-0000-000000000025';
select 'V9 autre utilisateur ne voit rien (attendu 0, 0)' t, (select count(*) from points_controle), (select count(*) from controles_taches);
insert into points_controle (espace_id, catalogue_id, libelle) values (:'esp', :'cat', 'Intrus');
select 'V10 refus ci-dessus attendu (non membre)' t;
update controles_taches set coche = true;
select 'V11 aucune modif (attendu false)' t, (select coche from controles_taches limit 1);
reset role;
select 'V11b vérif superuser (attendu false)' t, coche from controles_taches where tache_id = :'t1';
