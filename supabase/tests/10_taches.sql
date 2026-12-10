\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('cccccccc-0000-0000-0000-00000000000c','t1@test.fr'), ('dddddddd-0000-0000-0000-00000000000d','t2@test.fr');
set role authenticated;
set request.jwt.claim.sub = 'cccccccc-0000-0000-0000-00000000000c';
select creer_espace('prestataire','Cabinet T') as esp \gset
insert into clients (espace_id, nom) values (:'esp','Client T') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Domaine T') returning id as ent \gset
insert into taches_catalogue (espace_id, nom, recurrente, frequence, comptage, duree_forfait_min, justificatif_obligatoire)
  values (:'esp','DRM',true,'mois','forfait',30,true) returning id as drm \gset
insert into taches_catalogue (espace_id, nom) values (:'esp','DAE') returning id as dae \gset
select assigner_tache(:'drm', :'ent', (current_date - 40)::date) as asg \gset
select 'T1 statuts de base (attendu 4)' t, count(*) from statuts_taches;
select 'T2 DRM sur 12 mois d avance (attendu 14 : 2 passées + 12)' t, count(*) from taches where assignation_id = :'asg';
select generer_taches(:'esp') as nouvelles;
select 'T3 pas de doublon au 2e passage (attendu 0 ci-dessus, 14)' t, count(*) from taches where assignation_id = :'asg';
select assigner_tache(:'dae', :'ent', current_date) as asg2 \gset
select 'T4 ponctuelle : une seule (attendu 1)' t, count(*) from taches where assignation_id = :'asg2';
select id as t1 from taches where assignation_id = :'asg' order by echeance limit 1 \gset
select id as faite from statuts_taches where cle = 'faite' \gset
select id as afaire from statuts_taches where cle = 'a_faire' \gset
select changer_statut_tache(:'t1', :'faite') as provisoire;
select 'T5 faite, provisoire, temps forfait 30 min créé (attendu true, 30)' t, provisoire, (select round(extract(epoch from fin - debut)/60) from temps where id = taches.temps_id) from taches where id = :'t1';
insert into fichiers (espace_id, chemin, nom, tache_id) values (:'esp', :'esp' || '/x/accuse.pdf', 'accuse.pdf', :'t1');
select 'T6 justificatif déposé : plus provisoire (attendu false)' t, provisoire from taches where id = :'t1';
select changer_statut_tache(:'t1', :'afaire');
select 'T7 rouverte : temps à la corbeille (attendu null, 1)' t, (select fait_le from taches where id=:'t1'), (select count(*) from temps where tache_id = :'t1' and deleted_at is not null);
select desassigner_tache(:'asg');
select 'T8 désassignée : futures annulées, passées gardées (attendu 2 restantes)' t, count(*) from taches where assignation_id = :'asg' and deleted_at is null;
select generer_taches(:'esp');
select 'T9 rien de recréé après désassignation (attendu 2)' t, count(*) from taches where assignation_id = :'asg' and deleted_at is null;
insert into choses_a_faire (espace_id, titre) values (:'esp', 'URSSAF');
select 'T10 chose à faire sans client (attendu 1)' t, count(*) from choses_a_faire;
insert into storage.objects (bucket_id, name) values ('fichiers', :'esp' || '/x/accuse.pdf');
select 'T11 dépôt de fichier dans son espace (attendu 1)' t, count(*) from storage.objects;
select assigner_tache(:'drm', :'ent', current_date) as asg3 \gset
select arreter_prestation(:'cli', array[:'asg2']::uuid[]);
select 'T12 arrêt de prestation : DAE gardée, DRM annulée, client archivé (attendu 1, 0, true)' t,
  (select count(*) from taches where assignation_id = :'asg2' and deleted_at is null),
  (select count(*) from taches where assignation_id = :'asg3' and deleted_at is null),
  (select archived_at is not null from clients where id = :'cli');
-- Autre espace
set request.jwt.claim.sub = 'dddddddd-0000-0000-0000-00000000000d';
select creer_espace('prestataire','Cabinet U') as esp2 \gset
select 'T13 rien de visible ailleurs (attendu 0,0,0,0)' t, (select count(*) from taches), (select count(*) from taches_catalogue), (select count(*) from fichiers), (select count(*) from storage.objects);
insert into storage.objects (bucket_id, name) values ('fichiers', :'esp' || '/pirate.pdf');
select changer_statut_tache(:'t1', :'faite');
select generer_taches(:'esp');
select assigner_tache(:'drm', :'ent', current_date);
insert into fichiers (espace_id, chemin, nom) values (:'esp2', :'esp' || '/y/z.pdf', 'z.pdf');
reset role;
select 'T14 aucun fichier pirate (attendu 1)' t, count(*) from storage.objects;
