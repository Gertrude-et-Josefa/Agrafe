\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('28282828-0000-0000-0000-000000000001','t1@test.fr'), ('28282828-0000-0000-0000-000000000002','t2@test.fr');
set role authenticated; set request.jwt.claim.sub = '28282828-0000-0000-0000-000000000001';
select creer_espace('prestataire','Cab T') as esp \gset
insert into fichiers (espace_id, chemin, nom) values (:'esp', :'esp' || '/x/cond.pdf', 'cond.pdf') returning id as fic \gset
insert into trames (espace_id, nom, declaration, fichier_id, champs) values (:'esp', 'Conditionnement ODG', 'conditionnement', :'fic', '[{"champ":"Zone de texte 1","info":"raison_sociale","ligne":null}]') returning id as tr \gset
select 'T1 trame créée (attendu 1)' x, count(*) from trames where espace_id = :'esp';
insert into taches_catalogue (espace_id, nom, recurrente, special) values (:'esp', 'Conditionnement', false, 'conditionnement');
select 'T2 tâche générique conditionnement (attendu 1)' x, count(*) from taches_catalogue where special = 'conditionnement';
insert into taches_catalogue (espace_id, nom, recurrente, special) values (:'esp', 'Autre', false, 'inconnu');
select 'T3 refus ci-dessus attendu' x;
update trames set champs = '{"a":1}' where id = :'tr';
select 'T4 refus ci-dessus attendu (pas une liste)' x;
set request.jwt.claim.sub = '28282828-0000-0000-0000-000000000002';
select creer_espace('prestataire','Cab U') as esp2 \gset
select 'T5 trames d''un autre espace invisibles (attendu 0)' x, count(*) from trames where espace_id = :'esp';
insert into trames (espace_id, nom, fichier_id) values (:'esp2', 'Vol', :'fic');
select 'T6 refus ci-dessus attendu (fichier d''un autre espace)' x;
