-- Agrafe : reprise des temps D2F (Alexandre et Fabrice Thomas), octobre 2026, d'après la facture du 10/11/2026.
-- Statut : facturable, facturé, payé. La facture ne donne pas les heures : début à 09:00. Heures de Paris.
-- Rejouable sans doublon : un temps du même client, le même jour, de même durée n'est pas réinséré ;
-- s'il était déjà saisi dans Agrafe, il passe en facturé et payé.

do $$
declare
  v_ent    uuid;
  v_client uuid;
  v_espace uuid;
  v_user   uuid;
  v_n      int;
begin
  select e.id, e.client_id, e.espace_id into v_ent, v_client, v_espace
    from public.entreprises e
   where e.deleted_at is null and e.nom ilike '%d2f%'
   order by (select count(*) from public.temps t where t.entreprise_id = e.id and t.deleted_at is null) desc, e.created_at
   limit 1;
  if v_ent is null then raise exception 'Entreprise D2F introuvable'; end if;
  raise notice 'D2F : entreprise %', v_ent;

  select user_id into v_user from public.membres where espace_id = v_espace;
  get diagnostics v_n = row_count;
  if v_n <> 1 then raise exception 'Espace avec % membres : personne à qui attribuer les temps', v_n; end if;

  create temp table reprise on commit drop as
  select l.ordre, l.note, l.duree::interval as duree,
         (l.debut::timestamp at time zone 'Europe/Paris') as debut
    from (values
      (1, '2026-10-05 09:00', '01:00:00', 'Déclaration de stocks et DRM septembre'),
      (2, '2026-10-06 09:00', '00:45:00', 'Prise de connaissance réponse douanes CRD / BL exemple / réponse')
    ) as l (ordre, debut, duree, note);

  update public.temps t set facturable = true, facture = true, paye = true
    from reprise r
   where t.client_id = v_client and t.deleted_at is null and t.fin is not null
     and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
     and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1
     and not (t.facture and t.paye);

  insert into public.temps (espace_id, user_id, client_id, entreprise_id, debut, fin, note, facturable, facture, paye, derniere_confirmation)
  select v_espace, v_user, v_client, v_ent, r.debut, r.debut + r.duree, r.note, true, true, true, r.debut + r.duree
    from reprise r
   where not exists (
     select 1 from public.temps t
      where t.client_id = v_client and t.deleted_at is null and t.fin is not null
        and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
        and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1)
   order by r.ordre;
  get diagnostics v_n = row_count;
  raise notice '% temps ajoutés', v_n;
end;
$$;

-- Contrôle : attendu 2 temps, 01:45:00 (1,75 h), facturés et payés
select to_char(t.debut at time zone 'Europe/Paris', 'DD/MM/YYYY HH24:MI') as debut,
       to_char(t.fin - t.debut, 'HH24:MI:SS') as duree,
       t.note, t.facture, t.paye
  from public.temps t
  join public.entreprises e on e.id = t.entreprise_id
 where t.deleted_at is null and e.nom ilike '%d2f%'
   and t.debut >= '2026-10-05 00:00+02' and t.debut < '2026-10-07 00:00+02'
 order by t.debut;
