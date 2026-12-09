-- Agrafe : reprise des temps SCEA Roc des Anges, octobre 2026, d'après la facture F-2026-0012 du 10/11/2026.
-- Statut : facturable, facturé, payé. La facture ne donne pas les heures : début à 09:00. Heures de Paris.
-- La visite porte l'étiquette déplacement (aller-retour de 42,8 km facturé).
-- Rejouable sans doublon : un temps du même client, le même jour, de même durée n'est pas réinséré ;
-- s'il était déjà saisi dans Agrafe, il passe en facturé et payé.

do $$
declare
  v_ent    uuid;
  v_client uuid;
  v_espace uuid;
  v_user   uuid;
  v_depl   uuid;
  v_n      int;
begin
  select e.id, e.client_id, e.espace_id into v_ent, v_client, v_espace
    from public.entreprises e
   where e.deleted_at is null and e.nom ilike '%scea%' and e.nom ilike '%roc%ange%'
   order by (select count(*) from public.temps t where t.entreprise_id = e.id and t.deleted_at is null) desc, e.created_at
   limit 1;
  if v_ent is null then raise exception 'Entreprise SCEA Roc des Anges introuvable'; end if;
  raise notice 'SCEA : entreprise %', v_ent;

  select user_id into v_user from public.membres where espace_id = v_espace;
  get diagnostics v_n = row_count;
  if v_n <> 1 then raise exception 'Espace avec % membres : personne à qui attribuer les temps', v_n; end if;

  select id into v_depl from public.etiquettes
   where espace_id = v_espace and compte_deplacement and deleted_at is null
   order by created_at limit 1;

  create temp table reprise on commit drop as
  select l.ordre, l.note, l.deplacement, l.duree::interval as duree,
         (l.debut::timestamp at time zone 'Europe/Paris') as debut
    from (values
      (1, '2026-10-02 09:00', '00:45:00', false, 'Mail informations complémentaires et autorisation'),
      (2, '2026-10-02 09:45', '02:15:00', true,  'Visite domaine, certification bio')
    ) as l (ordre, debut, duree, deplacement, note);

  update public.temps t set facturable = true, facture = true, paye = true
    from reprise r
   where t.client_id = v_client and t.deleted_at is null and t.fin is not null
     and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
     and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1
     and not (t.facture and t.paye);

  with ajoutes as (
    insert into public.temps (espace_id, user_id, client_id, entreprise_id, debut, fin, note, facturable, facture, paye, derniere_confirmation)
    select v_espace, v_user, v_client, v_ent, r.debut, r.debut + r.duree, r.note, true, true, true, r.debut + r.duree
      from reprise r
     where not exists (
       select 1 from public.temps t
        where t.client_id = v_client and t.deleted_at is null and t.fin is not null
          and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
          and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1)
    returning id, debut
  )
  insert into public.temps_etiquettes (temps_id, etiquette_id, espace_id)
  select a.id, v_depl, v_espace
    from ajoutes a join reprise r on r.debut = a.debut
   where r.deplacement and v_depl is not null;

  select count(*) into v_n from public.temps
   where client_id = v_client and deleted_at is null
     and debut >= '2026-10-02 00:00+02' and debut < '2026-10-03 00:00+02';
  raise notice '% temps le 02/10 pour la SCEA', v_n;
end;
$$;

-- Contrôle : attendu 2 temps, 03:00:00, facturés et payés, la visite avec 1 étiquette
select to_char(t.debut at time zone 'Europe/Paris', 'DD/MM/YYYY HH24:MI') as debut,
       to_char(t.fin - t.debut, 'HH24:MI:SS') as duree,
       t.note, t.facture, t.paye,
       (select count(*) from public.temps_etiquettes te where te.temps_id = t.id) as etiquettes
  from public.temps t
  join public.entreprises e on e.id = t.entreprise_id
 where t.deleted_at is null and e.nom ilike '%scea%' and e.nom ilike '%roc%ange%'
   and t.debut >= '2026-10-02 00:00+02' and t.debut < '2026-10-03 00:00+02'
 order by t.debut;
