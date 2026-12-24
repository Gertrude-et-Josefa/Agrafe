\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('50505050-0000-0000-0000-000000000050','pa@test.fr');
set role authenticated; set request.jwt.claim.sub = '50505050-0000-0000-0000-000000000050';
select creer_espace('prestataire','Cab PA') as esp \gset
select creer_espace('prestataire','Cab PB') as esp2 \gset
insert into contacts (espace_id, prenom, nom, reseau) values (:'esp', 'Anne', 'Partenaire', true) returning id as ct \gset
insert into organismes (espace_id, nom) values (:'esp', 'Interprofession') returning id as org \gset
insert into choses_a_faire (espace_id, titre, contact_id) values (:'esp', 'Mail à la rentrée', :'ct') returning id as ch \gset
insert into choses_a_faire (espace_id, titre, organisme_id) values (:'esp', 'Appeler', :'org');
select 'P1 choses liées à un partenaire' x, count(*) from choses_a_faire where contact_id = :'ct' or organisme_id = :'org';
insert into suivi (espace_id, type, cote, texte, chose_note_id) values (:'esp', 'note', 'prestataire', 'Note partenaire', :'ch');
select 'P2 note sans client ni entreprise (suivi du cabinet)' x, count(*) from suivi where espace_id = :'esp' and client_id is null and entreprise_id is null;
insert into choses_a_faire (espace_id, titre, contact_id) values (:'esp2', 'Intrus', :'ct');
select 'P3 partenaire d''un autre espace refusé (erreur ci-dessus)' x;
reset role;
