\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('27272727-0000-0000-0000-000000000001','p1@test.fr'), ('27272727-0000-0000-0000-000000000002','p2@test.fr');
set role authenticated; set request.jwt.claim.sub = '27272727-0000-0000-0000-000000000001';
select creer_espace('prestataire','Cab P') as esp \gset
insert into clients (espace_id, nom) values (:'esp','Client P') returning id as cli \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent P') returning id as ent \gset
insert into entreprises (espace_id, client_id, nom) values (:'esp', :'cli', 'Ent Q') returning id as ent2 \gset
insert into produits (espace_id, client_id, entreprise_id, millesime, code_produit, nom, revendicable_hl, source)
  values (:'esp', :'cli', :'ent', 2026, '3R664 AI', 'COTES CATALANES RG SYRAH N', 15, 'declaration') returning id as pr \gset
select 'P1 produit créé (attendu 1)' x, count(*) from produits where entreprise_id = :'ent';
insert into produits (espace_id, client_id, entreprise_id, millesime, code_produit) values (:'esp', :'cli', :'ent', 2026, '3R664 AI');
select 'P2 refus ci-dessus attendu (doublon)' x;
insert into produits (espace_id, client_id, entreprise_id, millesime, code_produit) values (:'esp', :'cli', :'ent', 2025, '3R664 AI');
select 'P3 autre millésime accepté (attendu 2)' x, count(*) from produits where entreprise_id = :'ent';
insert into cuvees (espace_id, client_id, entreprise_id, nom, produit_id, contenance_cl) values (:'esp', :'cli', :'ent', 'Syrah', :'pr', 75);
select 'P4 cuvée sous produit (attendu 1)' x, count(*) from cuvees where produit_id = :'pr';
insert into cuvees (espace_id, client_id, entreprise_id, nom, produit_id) values (:'esp', :'cli', :'ent2', 'Mauvaise', :'pr');
select 'P5 refus ci-dessus attendu (produit d''une autre entreprise)' x;
update produits set deleted_at = now() where id = :'pr';
insert into produits (espace_id, client_id, entreprise_id, millesime, code_produit) values (:'esp', :'cli', :'ent', 2026, '3R664 AI');
select 'P6 recréé après corbeille (attendu 1 actif)' x, count(*) from produits where entreprise_id = :'ent' and millesime = 2026 and deleted_at is null;
set request.jwt.claim.sub = '27272727-0000-0000-0000-000000000002';
select creer_espace('prestataire','Cab R') as esp2 \gset
select 'P7 produits d''un autre espace invisibles (attendu 0)' x, count(*) from produits where espace_id = :'esp';
insert into produits (espace_id, entreprise_id, millesime, code_produit) values (:'esp', :'ent', 2026, '1B184N');
select 'P8 refus ci-dessus attendu' x;
