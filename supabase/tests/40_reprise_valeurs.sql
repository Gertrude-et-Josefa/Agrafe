\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('48484848-0000-0000-0000-000000000048','r@test.fr');
set role authenticated; set request.jwt.claim.sub = '48484848-0000-0000-0000-000000000048';
select creer_espace('prestataire','Cab R') as esp \gset
reset role;
select _installer_fiche_viticole(:'esp');
select _ajouter_statut(:'esp');
set role authenticated; set request.jwt.claim.sub = '48484848-0000-0000-0000-000000000048';
insert into clients (espace_id, nom) values (:'esp', 'Client') returning id as cl \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cl', 'Domaine') returning id as en \gset
select f.id as defaut from fiches_types f where f.espace_id = :'esp' and f.cible = 'entreprise' and f.par_defaut \gset
select f.id as viti from fiches_types f where f.espace_id = :'esp' and f.cible = 'entreprise' and f.nom = 'Viticole' \gset
select c.id as siret_d from champs c join rubriques r on r.id = c.rubrique_id where r.fiche_type_id = :'defaut' and c.nom = 'SIRET' \gset
select c.id as statut_d from champs c join rubriques r on r.id = c.rubrique_id where r.fiche_type_id = :'defaut' and c.nom = 'Statut' \gset
select o.id as sasu from options_champs o where o.champ_id = :'statut_d' and o.libelle = 'SASU' \gset
update entreprises set fiche_type_id = :'defaut' where id = :'en';
insert into valeurs_champs (champ_id, cible_id, espace_id, valeur) values (:'siret_d', :'en', :'esp', '"40188388900016"'), (:'statut_d', :'en', :'esp', to_jsonb(:'sasu'::text));
update entreprises set fiche_type_id = :'viti' where id = :'en';
select 'V1 SIRET repris dans la fiche Viticole (attendu 40188388900016)' x, v.valeur from valeurs_champs v join champs c on c.id = v.champ_id join rubriques r on r.id = c.rubrique_id where r.fiche_type_id = :'viti' and c.nom = 'SIRET' and v.cible_id = :'en';
select 'V2 Statut repris par libellé (attendu SASU)' x, o.libelle from valeurs_champs v join champs c on c.id = v.champ_id join rubriques r on r.id = c.rubrique_id join options_champs o on o.id::text = v.valeur #>> '{}' where r.fiche_type_id = :'viti' and c.nom = 'Statut' and v.cible_id = :'en';
select 'V3 anciennes valeurs gardées (attendu 2)' x, count(*) from valeurs_champs where champ_id in (:'siret_d', :'statut_d') and cible_id = :'en';
update entreprises set fiche_type_id = :'defaut' where id = :'en';
select 'V4 retour sans doublon ni écrasement (attendu 40188388900016)' x, valeur from valeurs_champs where champ_id = :'siret_d' and cible_id = :'en';
reset role;
