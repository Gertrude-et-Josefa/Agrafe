-- Agrafe : reprise des temps de Jacky Jacob, juillet et août 2026 (10 temps, 06:01:30),
-- facturés sur la facture F-2026-0008 du 08/09/2026 (6 h), payée le 14/09/2026.
-- Statut : facturable, facturé, payé. Les captures ne donnent pas les heures : chaque journée
-- commence à 09:00 et les temps s'enchaînent. Heures de Paris.
-- Rejouable sans doublon : un temps du même client, le même jour, de même durée n'est pas réinséré ;
-- s'il était déjà saisi dans Agrafe, il passe en facturé et payé.

do $$
declare
  v_client uuid;
  v_espace uuid;
  v_user   uuid;
  v_n      int;
begin
  select count(distinct c.id), min(c.id::text)::uuid into v_n, v_client
    from public.clients c
    left join public.entreprises e on e.client_id = c.id and e.deleted_at is null
   where c.deleted_at is null
     and (c.nom ilike '%jacky%jacob%' or e.nom ilike '%jacky%jacob%');
  if v_n <> 1 then raise exception 'Client Jacky Jacob introuvable ou en double (% trouvé)', v_n; end if;
  select espace_id into v_espace from public.clients where id = v_client;

  select user_id into v_user from public.membres where espace_id = v_espace;
  get diagnostics v_n = row_count;
  if v_n <> 1 then raise exception 'Espace avec % membres : personne à qui attribuer les temps', v_n; end if;

  create temp table reprise on commit drop as
  with lignes (ordre, jour, duree, note) as (values
    (1,  '2026-07-27', '01:31:57', 'Procuration, résumé réunion douane'),
    (2,  '2026-07-27', '00:54:08', 'Rendez-vous douane'),
    (3,  '2026-07-29', '00:41:56', 'Signatures procurations, mail douanes'),
    (4,  '2026-07-29', '00:21:08', 'Tél douanes'),
    (5,  '2026-07-30', '00:15:00', 'Coordination avec Jean Adrien plan de cave'),
    (6,  '2026-07-30', '00:30:18', 'Signature électronique'),
    (7,  '2026-08-11', '00:06:22', null),
    (8,  '2026-08-13', '00:03:59', 'Kbis'),
    (9,  '2026-08-13', '00:37:24', 'Conventions LL et NN'),
    (10, '2026-08-13', '00:59:18', 'Conventions JJ')
  )
  select l.ordre, l.note, l.duree::interval as duree,
         ((l.jour || ' 09:00')::timestamp at time zone 'Europe/Paris')
           + coalesce(sum(l.duree::interval) over (partition by l.jour order by l.ordre
                      rows between unbounded preceding and 1 preceding), interval '0') as debut
    from lignes l;

  update public.temps t set facturable = true, facture = true, paye = true
    from reprise r
   where t.client_id = v_client and t.deleted_at is null and t.fin is not null
     and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
     and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1
     and not (t.facture and t.paye);

  insert into public.temps (espace_id, user_id, client_id, entreprise_id, debut, fin, note, facturable, facture, paye, derniere_confirmation)
  select v_espace, v_user, v_client,
         coalesce(
           (to_jsonb(c) ->> 'entreprise_defaut_id')::uuid,
           (select e.id from public.entreprises e
             where e.client_id = c.id and e.deleted_at is null and e.archived_at is null
             order by e.created_at limit 1)),
         r.debut, r.debut + r.duree, r.note, true, true, true, r.debut + r.duree
    from reprise r
    join public.clients c on c.id = v_client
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

-- Contrôle : attendu 10 temps, 06:01:30, tous facturés et payés
select count(*) as temps,
       to_char(sum(t.fin - t.debut), 'HH24:MI:SS') as total,
       count(*) filter (where t.facture and t.paye) as factures_et_payes
  from public.temps t
  join public.clients c on c.id = t.client_id
 where t.deleted_at is null and c.nom ilike '%jacky%jacob%'
   and t.debut >= '2026-07-27 00:00+02' and t.debut < '2026-08-14 00:00+02';
