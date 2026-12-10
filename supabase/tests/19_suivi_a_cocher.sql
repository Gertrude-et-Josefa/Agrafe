\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('25252525-0000-0000-0000-000000000025','s1@test.fr');
set role authenticated; set request.jwt.claim.sub = '25252525-0000-0000-0000-000000000025';
select creer_espace('prestataire','Cab S') as esp \gset
insert into clients (espace_id, nom) values (:'esp','Client S') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent S') returning id as ent \gset
insert into taches (espace_id, nom, entreprise_id, client_id) values (:'esp','DRM', :'ent', :'cli') returning id as t1 \gset
insert into suivi (espace_id, client_id, entreprise_id, type, texte, tache_id) values (:'esp', :'cli', :'ent', 'note', 'Texte libre', :'t1');
insert into suivi (espace_id, client_id, entreprise_id, type, texte, tache_id, a_cocher) values (:'esp', :'cli', :'ent', 'note', 'Vérifier les stocks', :'t1', true);
select 'S1 une note, une case (attendu 1, 1)' t, count(*) filter (where not a_cocher), count(*) filter (where a_cocher) from suivi where tache_id = :'t1';
update suivi set coche = true where tache_id = :'t1' and a_cocher;
select 'S2 case cochée (attendu true)' t, coche from suivi where tache_id = :'t1' and a_cocher;
