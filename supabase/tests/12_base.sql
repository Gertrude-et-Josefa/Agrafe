\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('abababab-0000-0000-0000-00000000000a','b1@test.fr'), ('cdcdcdcd-0000-0000-0000-00000000000c','b2@test.fr');
set role authenticated;
set request.jwt.claim.sub = 'abababab-0000-0000-0000-00000000000a';
select creer_espace('prestataire','Cabinet B') as esp \gset
select 'B1 neutre : aucun onglet (attendu 0)' t, count(*) from bases_onglets;
select activer_pack(:'esp', 'viticole', true);
select 'B2 pack : 4 onglets, 15 colonnes, aucune ligne (attendu 4, 15, 0)' t, (select count(*) from bases_onglets), (select count(*) from bases_colonnes), (select count(*) from bases_lignes);
select activer_pack(:'esp', 'viticole', false);
select 'B3 désactivé : archivés, rien supprimé (attendu 4, 0)' t, (select count(*) from bases_onglets where archived_at is not null), (select count(*) from bases_lignes where deleted_at is null);
select activer_pack(:'esp', 'viticole', true);
select 'B4 réactivé : pas de doublon (attendu 4, 0 archivé)' t, (select count(*) from bases_onglets), (select count(*) from bases_onglets where archived_at is not null);
select id as dae from bases_onglets where origine = 'codes_dae' \gset
select importer_lignes(:'dae', '[{"a":"1"},{"a":"2"},{"a":"3"}]'::jsonb) as importees;
select 'B5 import 3 lignes + journal (attendu 3, 1)' t, (select count(*) from bases_lignes where onglet_id = :'dae'), (select count(*) from journal where action = 'import');
insert into clients (espace_id, nom) values (:'esp','Client B') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Domaine B') returning id as ent \gset
select id as app from bases_lignes where onglet_id = :'dae' limit 1 \gset
insert into cuvees (espace_id, client_id, entreprise_id, nom, appellation_id) values (:'esp', :'cli', :'ent', 'Les Pins', :'app');
insert into dossiers (espace_id, nom) values (:'esp', 'Trames') returning id as dos \gset
insert into documents (espace_id, dossier_id, titre, contenu) values (:'esp', :'dos', 'Trame bio', '# Avant');
insert into fichiers (espace_id, chemin, nom) values (:'esp', :'esp' || '/c/cdc.pdf', 'cdc.pdf') returning id as fic \gset
insert into cahiers_charges (espace_id, nom, fichier_id) values (:'esp', 'AOP Côtes du Roussillon', :'fic');
select 'B6 cuvée, document, cahier (attendu 1,1,1)' t, (select count(*) from cuvees), (select count(*) from documents), (select count(*) from cahiers_charges);
update bases_lignes set deleted_at = now() where id = :'app';
select 'B7 corbeille au journal (attendu 1)' t, count(*) from journal where action = 'corbeille' and table_nom = 'bases_lignes';
set request.jwt.claim.sub = 'cdcdcdcd-0000-0000-0000-00000000000c';
select 'B8 étranger : rien (attendu 0,0,0,0)' t, (select count(*) from bases_onglets), (select count(*) from cuvees), (select count(*) from documents), (select count(*) from cahiers_charges);
select importer_lignes(:'dae', '[{"x":1}]'::jsonb);
select activer_pack(:'esp', 'viticole', false);
select creer_espace('prestataire','Autre') as esp2 \gset
insert into cuvees (espace_id, entreprise_id, nom) values (:'esp2', :'ent', 'intrus');
insert into documents (espace_id, dossier_id, titre) values (:'esp2', :'dos', 'intrus');
select 'B9 quatre refus ci-dessus attendus' t;
