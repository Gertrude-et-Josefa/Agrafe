\set ON_ERROR_STOP 0
\copy public.referentiel_viticole (code_inao, siqo, appellation, libelle, couleur, cepage, type, code_negociant, nc8_moins_2l, nc8_2_10l, nc8_plus_10l) from '/tmp/gamma/ref_sans_interpro.csv' with (format csv, header true)
insert into auth.users (id,email) values ('29292929-0000-0000-0000-000000000001','i1@test.fr'), ('29292929-0000-0000-0000-000000000002','iadmin@test.fr');
insert into administrateurs (user_id) values ('29292929-0000-0000-0000-000000000002');
set role authenticated;
set request.jwt.claim.sub = '29292929-0000-0000-0000-000000000001';
select creer_espace('prestataire','Cabinet I') as esp \gset
select activer_pack(:'esp', 'viticole', true);
select 'I1 Collioure ajoutée avant les codes (attendu 3)' t, ajouter_appellation(:'esp', 'AOP', 'Collioure');
select 'I2 colonnes interpro présentes (attendu 3)' t, count(*) from bases_colonnes where cle like 'interpro_%' and deleted_at is null;
-- une case saisie à la main ne doit pas être remplacée
update bases_lignes l set valeurs = l.valeurs || jsonb_build_object((select id::text from bases_colonnes where cle = 'interpro_plus_10l' and deleted_at is null), 'SAISI')
 where l.valeurs ->> (select id::text from bases_colonnes where cle = 'libelle' and deleted_at is null) = 'Collioure blanc';
select 'I3 prestataire ne peut pas lancer la complétion : refus ci-dessous' t;
select completer_appellations();
reset role;
-- nouvel import du référentiel, avec les codes
truncate referentiel_viticole;
\copy public.referentiel_viticole (code_inao, siqo, appellation, libelle, couleur, cepage, type, code_negociant, nc8_moins_2l, nc8_2_10l, nc8_plus_10l, interpro_moins_2l, interpro_2_10l, interpro_plus_10l) from '/tmp/gamma/ref_out.csv' with (format csv, header true)
set role authenticated;
set request.jwt.claim.sub = '29292929-0000-0000-0000-000000000002';
select 'I4 complétion par l administratrice (attendu > 0)' t, completer_appellations();
set request.jwt.claim.sub = '29292929-0000-0000-0000-000000000001';
select 'I5 Collioure blanc : 5734 / 8734 / SAISI gardé' t,
  l.valeurs ->> (select id::text from bases_colonnes where cle = 'interpro_moins_2l' and deleted_at is null) m2,
  l.valeurs ->> (select id::text from bases_colonnes where cle = 'interpro_2_10l' and deleted_at is null) m10,
  l.valeurs ->> (select id::text from bases_colonnes where cle = 'interpro_plus_10l' and deleted_at is null) p10
  from bases_lignes l where l.valeurs ->> (select id::text from bases_colonnes where cle = 'libelle' and deleted_at is null) = 'Collioure blanc';
select 'I6 nouvelle appellation reprise avec ses codes (CDR rouge 8737)' t, ajouter_appellation(:'esp', 'AOP', 'Côtes du Roussillon');
select 'I7' t, l.valeurs ->> (select id::text from bases_colonnes where cle = 'interpro_moins_2l' and deleted_at is null) from bases_lignes l
 where l.valeurs ->> (select id::text from bases_colonnes where cle = 'libelle' and deleted_at is null) = 'Côtes du Roussillon rouge';
