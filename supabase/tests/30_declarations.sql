\set ON_ERROR_STOP 0
\i supabase/tests/donnees_declarations_essai.sql
insert into auth.users (id,email) values ('36363636-0000-0000-0000-000000000036','d1@test.fr'), ('36363636-0000-0000-0000-000000000037','d2@test.fr');
select 'D0 lignes du pack 66 (attendu 162)' x, count(*) from referentiel_declarations where pack = '66';
select 'D1 clés uniques (attendu 162 162)' x, count(*), count(distinct cle) from referentiel_declarations where pack = '66';
select 'D2 deux origines pour le conditionnement Banyuls (attendu Cahier des charges, Formulaire)' x, string_agg(distinct origine, ', ' order by origine) from referentiel_declarations where appellation = 'Banyuls' and declaration = 'conditionnement' and portee = 'Toutes';
select 'D3 normalisation (attendu cotes catalanes)' x, _norm('  CÔTES  Catalanes ');
set role authenticated; set request.jwt.claim.sub = '36363636-0000-0000-0000-000000000036';
select creer_espace('prestataire','Cab D') as esp \gset
reset role;
update espaces set pack = 'viticole' where id = :'esp';
select _installer_base_viticole(:'esp');
update espaces set packs = '{66}' where id = :'esp';
set role authenticated; set request.jwt.claim.sub = '36363636-0000-0000-0000-000000000036';
select 'D4 pack 66 actif : déclarations visibles (attendu 162)' x, count(*) from referentiel_declarations;
select id as onglet from bases_onglets where espace_id = :'esp' and origine = 'appellations' \gset
select (select id from bases_colonnes where onglet_id = :'onglet' and cle = 'appellation') as c_app, (select id from bases_colonnes where onglet_id = :'onglet' and cle = 'siqo') as c_siqo \gset
insert into bases_lignes (espace_id, onglet_id, valeurs) values (:'esp', :'onglet', jsonb_build_object(:'c_app', 'RIVESALTES', :'c_siqo', 'AOP')) returning id as l_ri \gset
insert into bases_lignes (espace_id, onglet_id, valeurs) values (:'esp', :'onglet', jsonb_build_object(:'c_app', 'Côtes du Roussillon', :'c_siqo', 'AOP')) returning id as l_cr \gset
insert into bases_lignes (espace_id, onglet_id, valeurs) values (:'esp', :'onglet', jsonb_build_object(:'c_app', 'Grand Roussillon', :'c_siqo', 'AOP')) returning id as l_gr \gset
insert into clients (espace_id, nom) values (:'esp','Client D') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent D') returning id as ent \gset
insert into cuvees (espace_id, client_id, entreprise_id, nom, appellation_id, millesimes) values (:'esp', :'cli', :'ent', 'Riv', :'l_ri', '{2026}');
insert into cuvees (espace_id, client_id, entreprise_id, nom, appellation_id, millesimes) values (:'esp', :'cli', :'ent', 'CR', :'l_cr', '{2026}');
insert into cuvees (espace_id, client_id, entreprise_id, nom, appellation_id, millesimes) values (:'esp', :'cli', :'ent', 'GR', :'l_gr', '{2025}');
insert into taches_catalogue (espace_id, nom, special) values (:'esp', 'Revendication', 'revendication') returning id as cat \gset
select assigner_tache(:'cat', :'ent', current_date) as a \gset
select 'D5 échéances (attendu CR 2027-05-31, GR 2028-04-30, Rivesaltes au plus tôt 2027-12-15)' x, string_agg(appellation || ' ' || coalesce(echeance::text, 'sans'), ' | ' order by appellation) from taches where assignation_speciale = :'a';
insert into taches_catalogue (espace_id, nom, special) values (:'esp', 'Identification', 'identification') returning id as di \gset
select assigner_tache(:'di', :'ent', current_date) as adi \gset
select generer_taches(:'esp');
select 'D6 identification : une tâche sans échéance, pas de doublon (attendu 1, sans)' x, count(*), coalesce(max(echeance)::text, 'sans') from taches where assignation_speciale = :'adi';
update taches set deleted_at = now() where assignation_speciale = :'adi';
select generer_taches(:'esp');
select 'D6b supprimée, non recréée (attendu 0)' x, count(*) from taches where assignation_speciale = :'adi' and deleted_at is null;
insert into taches_catalogue (espace_id, nom, special) values (:'esp', 'Bidon', 'bidon');
select 'D7 refus ci-dessus attendu (type inconnu)' x;
reset role;
