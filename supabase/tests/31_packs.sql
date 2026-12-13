\set ON_ERROR_STOP 0
\i supabase/tests/donnees_declarations_essai.sql
insert into auth.users (id,email) values ('37373737-0000-0000-0000-000000000037','adm@test.fr'), ('37373737-0000-0000-0000-000000000038','pr@test.fr');
insert into administrateurs (user_id) values ('37373737-0000-0000-0000-000000000037');
select 'P0 pack 66 (attendu Roussillon, 3 vignobles)' x, nom, array_length(vignobles, 1) from packs where code = '66';
set role authenticated; set request.jwt.claim.sub = '37373737-0000-0000-0000-000000000038';
select creer_espace('prestataire','Cab P') as esp \gset
select 'P1 sans pack : aucune déclaration (attendu 0)' x, count(*) from referentiel_declarations;
update espaces set packs = '{66}' where id = :'esp';
select 'P2 refus ci-dessus attendu (le prestataire ne s''active pas un pack)' x;
select definir_packs(:'esp', '{66}');
select 'P3 refus ci-dessus attendu (pas administratrice)' x;
select espaces_administration();
select 'P4 refus ci-dessus attendu (liste réservée)' x;
insert into packs (code, nom) values ('11', 'Aude');
select 'P5 refus ci-dessus attendu (packs réservés)' x;
set request.jwt.claim.sub = '37373737-0000-0000-0000-000000000037';
select 'P6 administratrice : espace listé (attendu 1)' x, count(*) from espaces_administration() where id = :'esp';
select definir_packs(:'esp', '{99}');
select 'P7 refus ci-dessus attendu (pack inconnu)' x;
select definir_packs(:'esp', '{66}');
set request.jwt.claim.sub = '37373737-0000-0000-0000-000000000038';
select 'P8 pack actif : déclarations visibles (attendu 162)' x, count(*) from referentiel_declarations;
update espaces set nom = 'Cab P2' where id = :'esp';
select 'P9 le reste de l''espace reste modifiable (attendu Cab P2)' x, nom from espaces where id = :'esp';
reset role;
select 'P10 journal de l''activation (attendu au moins 1)' x, count(*) from journal where table_nom = 'espaces' and ligne_id = :'esp' and details::text like '%packs%';
select 'P11 vignoble dans le référentiel (attendu 1)' x, count(*) from information_schema.columns where table_name = 'referentiel_viticole' and column_name = 'vignoble';
-- Rappels par mail
set role authenticated; set request.jwt.claim.sub = '37373737-0000-0000-0000-000000000038';
select taches_a_rappeler();
select 'P12 refus ci-dessus attendu (rappels réservés au service)' x;
insert into clients (espace_id, nom) values (:'esp','Client P') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent P') returning id as ent \gset
insert into taches_catalogue (espace_id, nom, special) values (:'esp', 'Revendication', 'revendication') returning id as cat \gset
insert into taches (espace_id, catalogue_id, client_id, entreprise_id, nom, echeance) values (:'esp', :'cat', :'cli', :'ent', 'Revendication proche', current_date + 10) returning id as t1 \gset
insert into taches (espace_id, catalogue_id, client_id, entreprise_id, nom, echeance) values (:'esp', :'cat', :'cli', :'ent', 'Revendication lointaine', current_date + 40);
reset role; set role service_role;
select 'P13 à rappeler (attendu 1 : Revendication proche, pr@test.fr)' x, count(*), string_agg(tache || ' ' || email, ' | ') from taches_a_rappeler();
select marquer_rappels(array[:'t1']::uuid[]);
select 'P14 un seul envoi (attendu 0)' x, count(*) from taches_a_rappeler();
reset role;
set role authenticated; set request.jwt.claim.sub = '37373737-0000-0000-0000-000000000038';
select creer_espace('entreprise','Domaine P') as espe \gset
insert into taches_catalogue (espace_id, nom, special) values (:'espe', 'Revendication', 'revendication') returning id as cate \gset
insert into taches (espace_id, catalogue_id, nom, echeance) values (:'espe', :'cate', 'Revendication domaine', current_date + 5);
reset role; set role service_role;
select 'P15 espace entreprise exclu des rappels (attendu 0)' x, count(*) from taches_a_rappeler() where tache = 'Revendication domaine';
reset role;
