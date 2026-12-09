\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('aaaaaaaa-0000-0000-0000-00000000000a','f1@test.fr'), ('bbbbbbbb-0000-0000-0000-00000000000b','f2@test.fr');
set role authenticated;
set request.jwt.claim.sub = 'aaaaaaaa-0000-0000-0000-00000000000a';
select creer_espace('prestataire','Cabinet F','viticole') as esp \gset
insert into clients (espace_id, nom, adresse, distance_ar_km) values (:'esp','Client F','1 rue A', 12) returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Domaine F') returning id as ent \gset
select installer_fiches_types(:'esp');
select installer_fiches_types(:'esp');
select 'F1 fiches types installées une fois (attendu 3)' t, count(*) from fiches_types;
select 'F2 une seule par défaut côté entreprise (attendu Viticole)' t, nom from fiches_types where cible='entreprise' and par_defaut;
select dupliquer_fiche_type((select id from fiches_types where nom='Viticole')) as dup \gset
select 'F3 copie nommée Viticole 2, mêmes champs (attendu Viticole 2, 16)' t, f.nom, count(c.*) from fiches_types f join rubriques r on r.fiche_type_id=f.id join champs c on c.rubrique_id=r.id where f.id=:'dup' group by f.nom;
select fiche_type_par_defaut(:'dup');
select 'F4 par défaut changé (attendu Viticole 2)' t, nom from fiches_types where cible='entreprise' and par_defaut;
select c.id as statut from champs c join rubriques r on r.id=c.rubrique_id join fiches_types f on f.id=r.fiche_type_id where f.nom='Viticole' and c.nom='Statut' \gset
select id as earl from options_champs where champ_id=:'statut' and libelle='EARL' \gset
select id as scea from options_champs where champ_id=:'statut' and libelle='SCEA' \gset
insert into valeurs_champs (champ_id, cible_id, espace_id, valeur) values (:'statut', :'ent', :'esp', to_jsonb(:'earl'::text));
select retirer_option(:'earl', jsonb_build_array(jsonb_build_object('cible_id', :'ent', 'action', 'remplacer', 'par', :'scea')));
select 'F5 remplacé par SCEA et choix en corbeille (attendu true, true)' t, (select valeur = to_jsonb(:'scea'::text) from valeurs_champs where champ_id=:'statut' and cible_id=:'ent'), (select deleted_at is not null from options_champs where id=:'earl');
select id as sas from options_champs where champ_id=:'statut' and libelle='SAS' \gset
update valeurs_champs set valeur = to_jsonb(:'sas'::text) where champ_id=:'statut' and cible_id=:'ent';
select retirer_option(:'sas', jsonb_build_array(jsonb_build_object('cible_id', :'ent', 'action', 'conserver')));
select 'F6 conservé = archivé, valeur gardée (attendu true, true)' t, (select archived_at is not null and deleted_at is null from options_champs where id=:'sas'), (select valeur = to_jsonb(:'sas'::text) from valeurs_champs where champ_id=:'statut' and cible_id=:'ent');
select 'F7 adresse et distance recopiées ? (entreprise créée après : attendu 0)' t, count(*) from entreprises where distance_ar_km is not null;
insert into contacts (espace_id, nom, reseau) values (:'esp','Rey',true) returning id as ctc \gset
insert into contacts_clients (contact_id, client_id, espace_id, contexte) values (:'ctc', :'cli', :'esp', 'audit bio');
insert into contacts_entreprises (contact_id, entreprise_id, espace_id) values (:'ctc', :'ent', :'esp');
delete from contacts_entreprises where contact_id = :'ctc';
select 'F8 liens contact (attendu 1 client, 0 entreprise)' t, (select count(*) from contacts_clients), (select count(*) from contacts_entreprises);
select 'F9 journal des fiches alimenté (attendu > 0)' t, count(*) > 0 from journal where table_nom in ('champs','valeurs_champs','contacts');
-- Un autre espace
set request.jwt.claim.sub = 'bbbbbbbb-0000-0000-0000-00000000000b';
select creer_espace('prestataire','Cabinet G') as esp2 \gset
select 'F10 aucune fiche visible d un autre espace (attendu 0, 0, 0)' t, (select count(*) from fiches_types), (select count(*) from champs), (select count(*) from contacts);
insert into valeurs_champs (champ_id, cible_id, espace_id, valeur) values (:'statut', :'ent', :'esp2', '"x"');
select 'F11 écriture dans un autre espace refusée (attendu 0)' t, count(*) from valeurs_champs;
select installer_fiches_types(:'esp');
select dupliquer_fiche_type(:'dup');
select retirer_option(:'scea', '[]');
select installer_fiches_types(:'esp2');
select 'F12 espace sans pack : pas de fiche Viticole (attendu 2, 0)' t, count(*), count(*) filter (where nom='Viticole') from fiches_types;
delete from champs;
select 'F13 pas d effacement direct des champs (espace G : 0 ligne effacée, attendu > 0 restantes)' t, count(*) > 0 from champs;
reset role;
select 'F14 rien de modifié chez F par G (attendu 3 fiches types + copie = 4)' t, count(*) from fiches_types where espace_id = :'esp';
-- Pack viticole activé après coup
set role authenticated;
set request.jwt.claim.sub = 'bbbbbbbb-0000-0000-0000-00000000000b';
select activer_pack(:'esp2', 'viticole', true);
select 'F15 activation : Viticole créée et par défaut (attendu Viticole, viticole)' t, nom, (select pack from espaces where id=:'esp2') from fiches_types where cible='entreprise' and par_defaut;
select activer_pack(:'esp2', 'viticole', false);
select 'F16 désactivation : archivée, Par défaut revient (attendu 1, Par défaut)' t, (select count(*) from fiches_types where origine='viticole' and archived_at is not null), (select nom from fiches_types where cible='entreprise' and par_defaut);
select activer_pack(:'esp2', 'viticole', true);
select 'F17 réactivation sans doublon (attendu 1, 0 archivée)' t, count(*), count(*) filter (where archived_at is not null) from fiches_types where origine='viticole';
select activer_pack(:'esp', 'viticole', false);
reset role;
set role authenticated;
set request.jwt.claim.sub = 'bbbbbbbb-0000-0000-0000-00000000000b';
update espaces set siret = '123', modules = array['dae'] where id = :'esp2';
select 'F18 coordonnées et modules du cabinet (attendu 123, {dae})' t, siret, modules from espaces where id = :'esp2';
update espaces set siret = 'pirate' where id = :'esp';
reset role;
select 'F19 pas de modification d un autre cabinet (attendu null)' t, siret from espaces where id = :'esp';
