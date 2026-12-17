\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('43434343-0000-0000-0000-000000000043','r2@test.fr');
set role authenticated; set request.jwt.claim.sub = '43434343-0000-0000-0000-000000000043';
select creer_espace('prestataire','Cab R2') as esp \gset
select installer_fiches_types(:'esp');
reset role;
select _installer_fiche_viticole(:'esp');
select _ajouter_representant(:'esp');
select _ajouter_representant(:'esp');
select 'R1 un champ Représentant par fiche entreprise (attendu Par défaut 1, Viticole 1)' x, f.nom, count(c.id)
  from fiches_types f join rubriques r on r.fiche_type_id = f.id and r.nom = 'Identité' left join champs c on c.rubrique_id = r.id and c.nom = 'Représentant' and c.deleted_at is null
 where f.espace_id = :'esp' and f.cible = 'entreprise' group by f.nom order by f.nom;
