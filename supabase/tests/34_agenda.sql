\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('40404040-0000-0000-0000-000000000040','a1@test.fr'), ('40404040-0000-0000-0000-000000000041','a2@test.fr');
set role authenticated; set request.jwt.claim.sub = '40404040-0000-0000-0000-000000000040';
select creer_espace('prestataire','Cab A') as esp \gset
insert into choses_a_faire (espace_id, titre, echeance) values (:'esp', 'Appeler la banque', current_date) returning id as ch \gset
update choses_a_faire set agenda_evenement = 'ev1', agenda_calendrier = 'cal1', agenda_par = auth.uid() where id = :'ch';
select 'A1 mise à l''agenda par soi-même (attendu ev1)' x, agenda_evenement from choses_a_faire where id = :'ch';
update choses_a_faire set agenda_evenement = 'ev2', agenda_calendrier = null where id = :'ch';
select 'A2 refus ci-dessus attendu (agenda incomplet), toujours ev1' x, agenda_evenement from choses_a_faire where id = :'ch';
update choses_a_faire set agenda_par = '40404040-0000-0000-0000-000000000041' where id = :'ch';
select 'A3 refus ci-dessus attendu (agenda d''une autre personne)' x, agenda_par = auth.uid() as inchange from choses_a_faire where id = :'ch';
update choses_a_faire set titre = 'Appeler la banque (relance)', fait_le = now() where id = :'ch';
select 'A4 modification ordinaire possible (attendu ev1)' x, agenda_evenement from choses_a_faire where id = :'ch';
update choses_a_faire set agenda_evenement = null, agenda_calendrier = null, agenda_par = null where id = :'ch';
select 'A5 retirée de l''agenda (attendu vide)' x, agenda_evenement from choses_a_faire where id = :'ch';
set request.jwt.claim.sub = '40404040-0000-0000-0000-000000000041';
update choses_a_faire set agenda_evenement = 'ev9', agenda_calendrier = 'c9', agenda_par = auth.uid() where id = :'ch';
reset role;
select 'A6 personne hors de l''espace sans effet (attendu vide)' x, agenda_evenement from choses_a_faire where id = :'ch';
