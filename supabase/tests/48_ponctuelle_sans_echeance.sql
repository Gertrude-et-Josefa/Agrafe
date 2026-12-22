\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('48484848-0000-0000-0000-000000000048','p@test.fr');
set role authenticated; set request.jwt.claim.sub = '48484848-0000-0000-0000-000000000048';
select creer_espace('prestataire','Cab P5') as esp \gset
insert into clients (espace_id, nom) values (:'esp', 'Cl') returning id as cl \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cl', 'SARL') returning id as en \gset
insert into taches_catalogue (espace_id, nom, recurrente) values (:'esp', 'DAE', false) returning id as cp \gset
insert into taches_catalogue (espace_id, nom, recurrente, frequence, intervalle) values (:'esp', 'DRM', true, 'mois', 1) returning id as cr \gset
select assigner_tache(:'cp', :'en', null) as ap \gset
select 'S1 ponctuelle : une tâche sans échéance' x, count(*), bool_and(echeance is null) from taches where assignation_id = :'ap';
select generer_taches(:'esp');
select generer_taches(:'esp');
select 'S2 pas de doublon après régénération (attendu 1)' x, count(*) from taches where assignation_id = :'ap';
update taches set echeance = current_date + 5 where assignation_id = :'ap';
select generer_taches(:'esp');
select 'S3 échéance ajoutée plus tard, toujours 1' x, count(*), min(echeance) - current_date from taches where assignation_id = :'ap';
select assigner_tache(:'cp', :'en', current_date + 3) as ap2 \gset
select 'S4 ponctuelle avec date : comme avant' x, min(echeance) - current_date from taches where assignation_id = :'ap2';
select assigner_tache(:'cr', :'en', null) as ar \gset
select 'S5 récurrente sans date : démarre aujourd''hui' x, min(echeance) >= current_date, count(*) > 1 from taches where assignation_id = :'ar';
reset role;
