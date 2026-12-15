\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('41414141-0000-0000-0000-000000000041','s1@test.fr');
set role authenticated; set request.jwt.claim.sub = '41414141-0000-0000-0000-000000000041';
select creer_espace('prestataire','Cab S') as esp \gset
select installer_fiches_types(:'esp');
reset role;
select 'S1 nouvel espace : Statut dans chaque fiche entreprise (attendu fiches = statuts)' x,
  (select count(*) from fiches_types where espace_id = :'esp' and cible = 'entreprise') fiches,
  (select count(*) from champs c join rubriques r on r.id = c.rubrique_id where r.espace_id = :'esp' and c.nom = 'Statut') statuts;
select 'S2 10 formes juridiques' x, count(*) from options_champs o join champs c on c.id = o.champ_id join rubriques r on r.id = c.rubrique_id join fiches_types f on f.id = r.fiche_type_id
  where r.espace_id = :'esp' and c.nom = 'Statut' and f.nom = 'Par défaut';
select _ajouter_statut(:'esp');
select 'S3 rejouable sans doublon (attendu mêmes nombres)' x,
  (select count(*) from champs c join rubriques r on r.id = c.rubrique_id where r.espace_id = :'esp' and c.nom = 'Statut') statuts,
  (select count(*) from options_champs o join champs c on c.id = o.champ_id join rubriques r on r.id = c.rubrique_id where r.espace_id = :'esp' and c.nom = 'Statut') options;
set role authenticated;
select _ajouter_statut(:'esp');
reset role;
select 'S4 refus ci-dessus attendu (fonction interne)' x;
