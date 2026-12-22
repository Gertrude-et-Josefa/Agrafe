\set ON_ERROR_STOP 0
insert into auth.users (id,email) values ('49494949-0000-0000-0000-000000000049','t@test.fr'), ('49494949-0000-0000-0000-000000000050','x@test.fr');
set role authenticated; set request.jwt.claim.sub = '49494949-0000-0000-0000-000000000049';
select creer_espace('prestataire','Cab T') as esp \gset
insert into clients (espace_id, nom, role, telephone, email) values (:'esp', 'Joel Palous', 'Gérant', '0600', 'joel@pomeaux.fr') returning id as cl \gset
select 'T1 nouveau client : titulaire créé, prénom/nom découpés' x, ct.prenom, ct.nom, ct.fonction, ct.telephone, ct.email from contacts_clients cc join contacts ct on ct.id = cc.contact_id where cc.client_id = :'cl' and cc.titulaire;
select contact_id as tit from contacts_clients where client_id = :'cl' and titulaire \gset
insert into contacts_emails (espace_id, contact_id, email, libelle, ordre) values (:'esp', :'tit', 'joel@gmail.com', 'perso', 5);
select 'T2 deux e-mails, le premier reste en tête' x, count(*), (select email from contacts where id = :'tit') from contacts_emails where contact_id = :'tit' and deleted_at is null;
update contacts_emails set deleted_at = now() where contact_id = :'tit' and email = 'joel@pomeaux.fr';
select 'T3 premier supprimé : contacts.email suit et la fiche client aussi' x, (select email from contacts where id = :'tit'), (select email from clients where id = :'cl');
update contacts set prenom = 'Joël', fonction = 'Associé', telephone = '0611' where id = :'tit';
select 'T4 fiche client suit (nom, rôle, téléphone)' x, nom, role, telephone from clients where id = :'cl';
update clients set nom = 'Château Pomeaux' where id = :'cl';
update contacts set nom = 'PALOUS' where id = :'tit';
select 'T5 nom de fiche différent : non écrasé' x, nom from clients where id = :'cl';
insert into clients (espace_id, nom) values (:'esp', 'Maison Roc des Anges') returning id as cl2 \gset
select 'T6 plus de deux mots : tout dans le nom' x, ct.prenom, ct.nom from contacts_clients cc join contacts ct on ct.id = cc.contact_id where cc.client_id = :'cl2' and cc.titulaire;
set request.jwt.claim.sub = '49494949-0000-0000-0000-000000000050';
select 'T7 autre compte ne voit pas les e-mails (attendu 0)' x, count(*) from contacts_emails;
insert into contacts_emails (espace_id, contact_id, email) values (:'esp', :'tit', 'intrus@x.fr');
select 'T8 ajout refusé (erreur ci-dessus)' x;
reset role;
