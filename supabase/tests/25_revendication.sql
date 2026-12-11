\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('32323232-0000-0000-0000-000000000032','v1@test.fr'), ('32323232-0000-0000-0000-000000000033','v2@test.fr');
insert into referentiel_declarations (siqo, appellation, declaration, odg, echeance_jour, echeance_mois, decalage_annee, mode, source)
values ('IGP', 'Côtes Catalanes', 'revendication', 'ODG test', 31, 12, 1, 'une_fois', 'Cahier des charges, essai');
set role authenticated; set request.jwt.claim.sub = '32323232-0000-0000-0000-000000000032';
select creer_espace('prestataire','Cab V') as esp \gset
reset role;
update espaces set pack = 'viticole' where id = :'esp';
select _installer_base_viticole(:'esp');
set role authenticated; set request.jwt.claim.sub = '32323232-0000-0000-0000-000000000032';
select 'V0 référentiel caché au prestataire (attendu 0)' x, count(*) from referentiel_declarations;
select id as onglet from bases_onglets where espace_id = :'esp' and origine = 'appellations' \gset
select (select id from bases_colonnes where onglet_id = :'onglet' and cle = 'appellation') as c_app, (select id from bases_colonnes where onglet_id = :'onglet' and cle = 'siqo') as c_siqo \gset
insert into bases_lignes (espace_id, onglet_id, valeurs) values (:'esp', :'onglet', jsonb_build_object(:'c_app', 'Côtes Catalanes', :'c_siqo', 'IGP')) returning id as l_cc \gset
insert into bases_lignes (espace_id, onglet_id, valeurs) values (:'esp', :'onglet', jsonb_build_object(:'c_app', 'Collioure', :'c_siqo', 'AOP')) returning id as l_co \gset
insert into clients (espace_id, nom) values (:'esp','Client V') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent V') returning id as ent \gset
insert into cuvees (espace_id, client_id, entreprise_id, nom, appellation_id, millesimes) values (:'esp', :'cli', :'ent', 'Blanc', :'l_cc', '{2025,2026}');
insert into cuvees (espace_id, client_id, entreprise_id, nom, appellation_id, millesimes) values (:'esp', :'cli', :'ent', 'Rouge', :'l_cc', '{2026}');
insert into cuvees (espace_id, client_id, entreprise_id, nom, appellation_id, millesimes) values (:'esp', :'cli', :'ent', 'Collioure', :'l_co', '{2026}');
insert into taches_catalogue (espace_id, nom, special) values (:'esp', 'Revendication', 'revendication') returning id as cat \gset
select assigner_tache(:'cat', :'ent', current_date) as a \gset
select 'V1 tâches (attendu 3 : CC 2025, CC 2026, Collioure 2026)' x, count(*), string_agg(nom || ' / ' || coalesce(echeance::text, 'sans'), ' | ' order by nom) from taches where assignation_speciale = :'a';
select 'V2 aucune tâche générique (attendu 0)' x, count(*) from taches where assignation_id = :'a';
select generer_taches(:'esp');
select 'V3 rejouable, pas de doublon (attendu 3)' x, count(*) from taches where assignation_speciale = :'a';
reset role;
insert into referentiel_declarations (siqo, appellation, declaration, echeance_jour, echeance_mois, decalage_annee) values ('AOP', 'Collioure', 'revendication', 15, 12, 0);
set role authenticated; set request.jwt.claim.sub = '32323232-0000-0000-0000-000000000032';
select generer_taches(:'esp');
select 'V4 règle ajoutée : échéance complétée (attendu 2026-12-15)' x, echeance from taches where assignation_speciale = :'a' and appellation = 'Collioure';
insert into taches (espace_id, nom, assignation_speciale) values (:'esp', 'Intrus', gen_random_uuid());
select 'V5 refus ci-dessus attendu (assignation inconnue)' x;
set request.jwt.claim.sub = '32323232-0000-0000-0000-000000000033';
select generer_speciales(:'esp');
select 'V6 refus ci-dessus attendu (non membre)' x;
set request.jwt.claim.sub = '32323232-0000-0000-0000-000000000032';
update taches set deleted_at = now() where assignation_speciale = :'a' and millesime = 2025;
select generer_taches(:'esp');
select 'V7 échéance supprimée non recréée, les autres restent (attendu 2 actives, 3 en tout)' x, count(*) filter (where deleted_at is null), count(*) from taches where assignation_speciale = :'a';
-- Mois exclus
insert into taches_catalogue (espace_id, nom, recurrente, frequence, intervalle, jour_mois) values (:'esp', 'DRM', true, 'mois', 1, 10) returning id as drm \gset
select assigner_tache(:'drm', :'ent', date_trunc('month', current_date)::date + 9) as ad \gset
select 'V8 avant exclusion (attendu 13 ou 12)' x, count(*) from taches where assignation_id = :'ad' and deleted_at is null;
update taches_catalogue set mois_exclus = '{8,9}' where id = :'drm';
select generer_taches(:'esp');
select 'V9 août et septembre exclus (attendu 0)' x, count(*) from taches where assignation_id = :'ad' and deleted_at is null and extract(month from echeance) in (8,9);
select 'V10 les autres mois restent (attendu 10 ou 11)' x, count(*) from taches where assignation_id = :'ad' and deleted_at is null;
