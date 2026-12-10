\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('31313131-0000-0000-0000-000000000031','c1@test.fr');
insert into referentiel_viticole (code_inao, siqo, appellation, libelle, couleur, cepage) values ('9X001A', 'AOP', 'Essai', 'Essai Riesling', 'Blanc', 'Riesling'), ('9X001B', 'AOP', 'Essai', 'Essai blanc', 'Blanc', null);
set role authenticated; set request.jwt.claim.sub = '31313131-0000-0000-0000-000000000031';
select creer_espace('prestataire','Cab C') as esp \gset
reset role;
update espaces set pack = 'viticole' where id = :'esp';
set role authenticated; set request.jwt.claim.sub = '31313131-0000-0000-0000-000000000031';
select 'C1 lignes ajoutées (attendu 2)' x, ajouter_appellation(:'esp', 'AOP', 'Essai');
select 'C2 colonne Cépage présente (attendu 1)' x, count(*) from bases_colonnes c join bases_onglets o on o.id = c.onglet_id where o.espace_id = :'esp' and c.cle = 'cepage' and c.deleted_at is null;
select 'C3 cépage repris (attendu Riesling)' x, l.valeurs ->> c.id::text from bases_lignes l join bases_colonnes c on c.onglet_id = l.onglet_id and c.cle = 'cepage' where l.espace_id = :'esp' and l.valeurs ->> c.id::text is not null;
