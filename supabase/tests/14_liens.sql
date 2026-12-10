\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('15151515-0000-0000-0000-000000000015','l1@test.fr'), ('16161616-0000-0000-0000-000000000016','l2@test.fr');
set role authenticated;
set request.jwt.claim.sub = '15151515-0000-0000-0000-000000000015';
select creer_espace('prestataire','Cabinet L') as esp \gset
insert into clients (espace_id, nom) values (:'esp','Client L') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Domaine L') returning id as ent \gset
insert into taches (espace_id, client_id, entreprise_id, nom) values (:'esp', :'cli', :'ent', 'DAE') returning id as tac \gset
insert into suivi (espace_id, client_id, entreprise_id, texte) values (:'esp', :'cli', :'ent', 'Stock') returning id as sui \gset
insert into liens (espace_id, nom, url, source, suivi_id) values (:'esp', 'Stock 2026.xlsx', 'https://docs.google.com/spreadsheets/d/x', 'drive', :'sui');
insert into liens (espace_id, nom, url, dossier, tache_id) values (:'esp', 'Dossier DAE', 'https://drive.google.com/drive/folders/y', true, :'tac');
select 'L1 deux liens (attendu 2)' t, count(*) from liens;
insert into liens (espace_id, nom, url) values (:'esp', 'piège', 'javascript:alert(1)');
select 'L2 adresse non web refusée ci-dessus' t;
set request.jwt.claim.sub = '16161616-0000-0000-0000-000000000016';
select 'L3 étranger : rien (attendu 0)' t, count(*) from liens;
select creer_espace('prestataire','Autre') as esp2 \gset
insert into liens (espace_id, nom, url, tache_id) values (:'esp2', 'intrus', 'https://x.fr', :'tac');
select 'L4 refus ci-dessus attendu' t;
