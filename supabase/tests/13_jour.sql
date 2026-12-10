\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('12121212-0000-0000-0000-000000000012','j1@test.fr');
set role authenticated;
set request.jwt.claim.sub = '12121212-0000-0000-0000-000000000012';
select creer_espace('prestataire','Cabinet J') as esp \gset
insert into clients (espace_id, nom) values (:'esp','Client J') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Domaine J') returning id as ent \gset
insert into taches_catalogue (espace_id, nom, recurrente, frequence, intervalle, jour_mois) values (:'esp', 'DRM', true, 'mois', 1, 31) returning id as cat \gset
select assigner_tache(:'cat', :'ent', '2027-01-05') as asg \gset
select 'J1 le 31 ramené au dernier jour (attendu 2027-01-31, 2027-02-28)' t, (select min(echeance) from taches where deleted_at is null), (select echeance from taches where deleted_at is null and echeance between '2027-02-01' and '2027-02-28');
select id as premiere from taches where deleted_at is null order by echeance limit 1 \gset
-- une occurrence commencée (en cours) ne bouge pas, une annulée ne revient pas
update taches set statut_id = (select id from statuts_taches where espace_id = :'esp' and cle = 'en_cours') where id = :'premiere';
update taches set deleted_at = now() where deleted_at is null and echeance between '2027-03-01' and '2027-03-31';
update taches_catalogue set jour_mois = 10 where id = :'cat';
select 'J2 commencée gardée au 31/01 (attendu 1)' t, count(*) from taches where deleted_at is null and echeance = '2027-01-31';
select 'J3 nouvelles au 10 (attendu >= 10)' t, count(*) from taches where deleted_at is null and extract(day from echeance) = 10;
select 'J4 plus de 28/02 (attendu 0)' t, count(*) from taches where deleted_at is null and echeance = '2027-02-28';
update taches_catalogue set jour_mois = 31 where id = :'cat';
select 'J5 retour au 31 : février revient (attendu 1)' t, count(*) from taches where deleted_at is null and echeance = '2027-02-28';
select 'J6 mars annulé à la main jamais recréé (attendu 0)' t, count(*) from taches where deleted_at is null and echeance = '2027-03-31';
select 'J7 aucun doublon par date (attendu 0)' t, count(*) from (select echeance from taches where deleted_at is null group by echeance having count(*) > 1) x;
insert into taches_catalogue (espace_id, nom, recurrente, frequence, intervalle, jour_mois, mois_annee) values (:'esp', 'Déclaration de récolte', true, 'annee', 1, 10, 12) returning id as cat2 \gset
select assigner_tache(:'cat2', :'ent', '2027-01-05');
select 'J8 annuelle le 10/12 (attendu 2027-12-10)' t, min(echeance) from taches where catalogue_id = :'cat2' and deleted_at is null;
update taches_catalogue set mois_annee = 6, jour_mois = 30 where id = :'cat2';
select 'J9 changée au 30/06 (attendu 2027-06-30)' t, min(echeance) from taches where catalogue_id = :'cat2' and deleted_at is null;
select assigner_tache(:'cat', :'ent', '2027-01-01', '2027-04-15') as asg3 \gset
select 'J10 fin le 15/04 : dernière en avril (attendu 2027-04-10)' t, max(echeance) from taches where assignation_id = :'asg3' and deleted_at is null;
update taches_assignees set fin_le = null where id = :'asg3';
select 'J11 fin retirée : 12 mois (attendu > 2027-11-01)' t, max(echeance) > '2027-11-01' from taches where assignation_id = :'asg3' and deleted_at is null;
update taches_assignees set fin_le = '2027-02-20' where id = :'asg3';
select 'J12 fin avancée : rien après (attendu 2027-02-10)' t, max(echeance) from taches where assignation_id = :'asg3' and deleted_at is null;
