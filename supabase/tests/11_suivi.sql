\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('eeeeeeee-0000-0000-0000-00000000000e','s1@test.fr'), ('ffffffff-0000-0000-0000-00000000000f','s2@test.fr');
set role authenticated;
set request.jwt.claim.sub = 'eeeeeeee-0000-0000-0000-00000000000e';
select creer_espace('prestataire','Cabinet S') as esp \gset
insert into clients (espace_id, nom) values (:'esp','Client S') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Domaine S') returning id as ent \gset
insert into taches (espace_id, client_id, entreprise_id, nom) values (:'esp', :'cli', :'ent', 'DRM') returning id as tac \gset
insert into choses_a_faire (espace_id, titre, entreprise_id, client_id) values (:'esp', 'Rappeler', :'ent', :'cli') returning id as cho \gset
insert into suivi (espace_id, client_id, entreprise_id, texte, tache_id) values (:'esp', :'cli', :'ent', 'Sortir 2,5 hl', :'tac') returning id as n1 \gset
insert into suivi (espace_id, client_id, entreprise_id, type, texte, chose_id) values (:'esp', :'cli', :'ent', 'message', 'Rappeler', :'cho') returning id as n2 \gset
select 'S1 deux entrées (attendu 2)' t, count(*) from suivi;
update choses_a_faire set fait_le = now() where id = :'cho';
select 'S2 chose faite : note cochée (attendu true)' t, coche from suivi where id = :'n2';
insert into fichiers (espace_id, chemin, nom, suivi_id) values (:'esp', :'esp' || '/p/facture.pdf', 'facture.pdf', :'n2');
select 'S3 pièce jointe (attendu 1)' t, count(*) from fichiers where suivi_id = :'n2';
select 'S4 membres (attendu 1)' t, count(*) from membres_de(:'esp');
update suivi set deleted_at = now() where id = :'n1';
select 'S5 corbeille (attendu 1 visible)' t, count(*) from suivi where deleted_at is null;
-- Un autre utilisateur ne voit rien et ne peut rien écrire
set request.jwt.claim.sub = 'ffffffff-0000-0000-0000-00000000000f';
select 'S6 étranger : rien (attendu 0, 0)' t, (select count(*) from suivi), (select count(*) from membres_de(:'esp'));
insert into suivi (espace_id, texte) values (:'esp', 'intrus');
select creer_espace('prestataire','Autre') as esp2 \gset
insert into suivi (espace_id, entreprise_id, texte) values (:'esp2', :'ent', 'entreprise d un autre espace');
select 'S7 deux refus ci-dessus attendus' t;
reset role;
select 'S8 journal (attendu >= 4)' t, count(*) >= 4 from journal where table_nom = 'suivi';
