\set ON_ERROR_STOP 0
\copy public.referentiel_viticole (code_inao, siqo, appellation, libelle, couleur, type, code_negociant, nc8_moins_2l, nc8_2_10l, nc8_plus_10l) from '/tmp/ref/ref_import.csv' with (format csv, header true)
insert into auth.users (id,email) values ('19191919-0000-0000-0000-000000000019','r1@test.fr'), ('20202020-0000-0000-0000-000000000020','admin@test.fr');
insert into administrateurs (user_id) values ('20202020-0000-0000-0000-000000000020');
set role authenticated;
set request.jwt.claim.sub = '19191919-0000-0000-0000-000000000019';
select creer_espace('prestataire','Cabinet R') as esp \gset
select 'R1 prestataire ne voit pas le référentiel (attendu 0)' t, count(*) from referentiel_viticole;
select 'R2 pas de pack : refus ci-dessous' t;
select ajouter_appellation(:'esp', 'AOP', 'Collioure');
select activer_pack(:'esp', 'viticole', true);
select 'R3 onglets (attendu Appellations, Cépages)' t, string_agg(nom, ', ' order by ordre) from bases_onglets where deleted_at is null;
select 'R4 recherche « collio » (attendu AOP Collioure 3 f)' t, * from chercher_appellations(:'esp', 'collio');
select 'R5 ajout Collioure (attendu 3)' t, ajouter_appellation(:'esp', 'AOP', 'Collioure');
select 'R6 deuxième ajout : rien en double (attendu 0)' t, ajouter_appellation(:'esp', 'AOP', 'Collioure');
select 'R7 recherche : déjà ajoutée (attendu t)' t, deja from chercher_appellations(:'esp', 'Collioure') where appellation = 'Collioure';
select 'R8 ligne Collioure blanc' t, l.valeurs from bases_lignes l join bases_colonnes c on c.onglet_id = l.onglet_id and c.cle = 'libelle' where l.valeurs ->> c.id::text = 'Collioure blanc';
select 'R9 options couleur complétées' t, options from bases_colonnes where cle = 'couleur' and nom = 'Couleur' and onglet_id = (select id from bases_onglets where origine = 'appellations');
select 'R10 grosse IGP' t, ajouter_appellation(:'esp', 'IGP', 'COTES CATALANES PYRENEES ORIENTALES');
set request.jwt.claim.sub = '20202020-0000-0000-0000-000000000020';
select 'R11 administratrice voit le référentiel (attendu 57617)' t, count(*) from referentiel_viticole;
select 'R12 administratrice ne peut pas modifier : refus ci-dessous' t;
update referentiel_viticole set libelle = 'x' where code_inao = '1B489S';
select 'R13 étrangère à l espace : refus ci-dessous' t;
select ajouter_appellation(:'esp', 'AOP', 'Maury');
