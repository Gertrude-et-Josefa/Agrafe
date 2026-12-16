\set ON_ERROR_STOP 0
insert into referentiel_viticole (code_inao, siqo, appellation, libelle) values ('A1', 'AOP', 'Test', 'ANCIEN'), ('A2', 'AOP', 'Test', 'Pareil'), ('A3', 'AOP', 'Test', 'Absent');
select 'M1 chargement en deux paquets (attendu 2 puis 2)' x, charger_referentiel('[{"code_inao":"A1","siqo":"AOP","appellation":"Test","libelle":"Nouveau"},{"code_inao":"A2","siqo":"AOP","appellation":"Test","libelle":"Pareil"}]', true),
  charger_referentiel('[{"code_inao":"B1","libelle":"Ajout","categorie_accise":"W200"},{"code_inao":"","libelle":"sans code"}]');
select 'M2 aperçu (attendu nouvelles 1, modifiees 1, absentes 1, rejetees 1)' x, apercu_referentiel() - 'exemples_modifiees', apercu_referentiel() -> 'exemples_modifiees';
select 'M3 rien appliqué (attendu ANCIEN)' x, libelle from referentiel_viticole where code_inao = 'A1';
select 'M4 recharger vide d''abord (attendu 1)' x, charger_referentiel('[{"code_inao":"A1","libelle":"Nouveau"}]', true), (select count(*) from referentiel_import);
select annuler_import_referentiel();
select 'M5 annulation (attendu 0)' x, count(*) from referentiel_import;
insert into auth.users (id,email) values ('45454545-0000-0000-0000-000000000045','y@test.fr');
set role authenticated; set request.jwt.claim.sub = '45454545-0000-0000-0000-000000000045';
select charger_referentiel('[{"code_inao":"X","libelle":"x"}]', true);
select 'M6 refus ci-dessus attendu' x;
select apercu_referentiel();
select 'M7 refus ci-dessus attendu' x;
reset role;
