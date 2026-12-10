\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('23232323-0000-0000-0000-000000000023','d1@test.fr');
set role authenticated; set request.jwt.claim.sub = '23232323-0000-0000-0000-000000000023';
select creer_espace('prestataire','Cab D') as esp \gset
select creer_espace('prestataire','Autre D') as esp2 \gset
insert into choses_a_faire (espace_id, titre, note) values (:'esp','Dossier AMK','Voir avec Arnaud') returning id as cho \gset
insert into fichiers (espace_id, chemin, nom, chose_id) values (:'esp', :'esp' || '/a/amk.pdf', 'amk.pdf', :'cho');
select 'D1 note et fichier (attendu 1, Voir avec Arnaud)' t, (select count(*) from fichiers where chose_id = :'cho'), (select note from choses_a_faire where id = :'cho');
insert into fichiers (espace_id, chemin, nom, chose_id) values (:'esp2', :'esp2' || '/a/x.pdf', 'x.pdf', :'cho');
select 'D2 refus ci-dessus attendu' t;
