\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('47474747-0000-0000-0000-000000000047','r@test.fr'), ('47474747-0000-0000-0000-000000000048','x@test.fr');
set role authenticated; set request.jwt.claim.sub = '47474747-0000-0000-0000-000000000047';
select creer_espace('prestataire','Cab R') as esp \gset
insert into clients (espace_id, nom, note) values (:'esp', 'Cl', 'Ancienne note') returning id as cl \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cl', 'SARL'), (:'esp', :'cl', 'SCEA');
insert into notes_relation (espace_id, client_id, titre, contenu, fichier_nom) values (:'esp', :'cl', 'Fiche client', E'# Fiche\n- [ ] Envoyer', 'fiche.md') returning id as nr \gset
select 'R1 une ligne de Suivi par entreprise (attendu 2, lue)' x, count(*), bool_and(lu_le is not null), min(texte) from suivi where relation_id = :'nr';
update notes_relation set titre = 'Fiche client 2' where id = :'nr';
select 'R2 titre repris dans le Suivi' x, min(texte) from suivi where relation_id = :'nr';
update notes_relation set deleted_at = now() where id = :'nr';
select 'R3 corbeille : lignes de Suivi en corbeille (attendu 0 visibles)' x, count(*) from suivi where relation_id = :'nr' and deleted_at is null;
update notes_relation set deleted_at = null where id = :'nr';
select 'R4 restauration : lignes revenues (attendu 2)' x, count(*) from suivi where relation_id = :'nr' and deleted_at is null;
set request.jwt.claim.sub = '47474747-0000-0000-0000-000000000048';
select 'R5 autre compte ne voit rien (attendu 0)' x, count(*) from notes_relation;
insert into notes_relation (espace_id, client_id, titre) values (:'esp', :'cl', 'Intrus');
select 'R6 ajout refusé (erreur ci-dessus)' x;
reset role;
select 'R7 journal' x, count(*) > 0 from journal where table_nom = 'notes_relation';
-- Migration 54 : pièces jointes
set role authenticated; set request.jwt.claim.sub = '47474747-0000-0000-0000-000000000047';
insert into fichiers (espace_id, chemin, nom, relation_id) values (:'esp', :'esp' || '/f1/devis.pdf', 'devis.pdf', :'nr') returning id as f1 \gset
select 'R8 pièce jointe rattachée' x, count(*) from fichiers where relation_id = :'nr';
select creer_espace('prestataire','Cab R2') as esp2 \gset
insert into fichiers (espace_id, chemin, nom, relation_id) values (:'esp2', :'esp2' || '/f2/x.pdf', 'x.pdf', :'nr');
select 'R9 note d''un autre espace refusée (erreur ci-dessus)' x;
reset role;
