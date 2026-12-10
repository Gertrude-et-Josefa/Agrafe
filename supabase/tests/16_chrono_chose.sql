\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('22222222-0000-0000-0000-000000000022','c1@test.fr');
set role authenticated; set request.jwt.claim.sub = '22222222-0000-0000-0000-000000000022';
select creer_espace('prestataire','Cab C') as esp \gset
select creer_espace('prestataire','Autre') as esp2 \gset
insert into clients (espace_id, nom) values (:'esp','Cl') returning id as cli \gset
insert into choses_a_faire (espace_id, titre, client_id) values (:'esp','Rappeler', :'cli') returning id as cho \gset
insert into choses_a_faire (espace_id, titre) values (:'esp2','Autre') returning id as cho2 \gset
insert into temps (espace_id, client_id, debut, fin, chose_id) values (:'esp', :'cli', now() - interval '1 hour', now(), :'cho');
select 'C1 temps rattaché (attendu 1)' t, count(*) from temps where chose_id = :'cho';
insert into temps (espace_id, debut, fin, chose_id) values (:'esp', now() - interval '1 hour', now(), :'cho2');
select 'C2 refus ci-dessus attendu' t;
