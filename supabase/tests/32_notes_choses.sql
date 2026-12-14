\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('38383838-0000-0000-0000-000000000038','n1@test.fr'), ('38383838-0000-0000-0000-000000000039','n2@test.fr');
set role authenticated; set request.jwt.claim.sub = '38383838-0000-0000-0000-000000000038';
select creer_espace('prestataire','Cab N') as esp \gset
insert into choses_a_faire (espace_id, titre) values (:'esp', 'Facture brouillon') returning id as ch \gset
insert into suivi (espace_id, type, texte, chose_note_id, lu_le) values (:'esp', 'note', 'Retiraison semaine prochaine', :'ch', now());
select 'N1 note datée rattachée (attendu 1, heure présente)' x, count(*), bool_and(created_at is not null) from suivi where chose_note_id = :'ch';
select 'N2 la note n''est pas une ligne de chose à cocher (attendu 0)' x, count(*) from suivi where chose_id = :'ch';
update choses_a_faire set fait_le = now() where id = :'ch';
select 'N3 chose faite : la note n''est pas cochée (attendu f)' x, coche from suivi where chose_note_id = :'ch';
set request.jwt.claim.sub = '38383838-0000-0000-0000-000000000039';
select creer_espace('prestataire','Cab Autre') as esp2 \gset
insert into suivi (espace_id, type, texte, chose_note_id) values (:'esp2', 'note', 'intrus', :'ch');
select 'N4 refus ci-dessus attendu (chose d''un autre espace)' x;
select 'N5 notes d''un autre espace invisibles (attendu 0)' x, count(*) from suivi where chose_note_id = :'ch';
reset role;
