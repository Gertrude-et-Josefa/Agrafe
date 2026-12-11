\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('26262626-0000-0000-0000-000000000001','l1@test.fr'), ('26262626-0000-0000-0000-000000000002','l2@test.fr');
set role authenticated; set request.jwt.claim.sub = '26262626-0000-0000-0000-000000000001';
select creer_espace('prestataire','Cab L') as esp \gset
insert into labels (espace_id, nom) values (:'esp', 'HVE') returning id as hve \gset
insert into clients (espace_id, nom) values (:'esp','Client L') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent L') returning id as ent \gset
insert into cuvees (espace_id, client_id, entreprise_id, nom, labels) values (:'esp', :'cli', :'ent', 'Blanc', array[:'hve']::uuid[]);
select 'L1 cuvée labellisée (attendu 1)' x, count(*) from cuvees where :'hve' = any(labels);
set request.jwt.claim.sub = '26262626-0000-0000-0000-000000000002';
select creer_espace('prestataire','Cab M') as esp2 \gset
select 'L2 labels d''un autre espace invisibles (attendu 0)' x, count(*) from labels where espace_id = :'esp';
insert into labels (espace_id, nom) values (:'esp', 'Intrus');
select 'L3 refus ci-dessus attendu' x;
set request.jwt.claim.sub = '26262626-0000-0000-0000-000000000001';
update cuvees set labels = array[gen_random_uuid()] where nom = 'Blanc';
select 'L4 refus ci-dessus attendu (label inconnu)' x;
