-- Agrafe : reprise des temps de Jean-Adrien Sarda (Clos Valentine), juillet à décembre 2026 (11 temps).
-- Statut : facturable, facturé, payé. Heures de Paris.
-- L'ancien relevé ne donne pas les heures : chaque journée commence à 09:00 et les temps s'enchaînent.
-- Rejouable sans doublon : un temps du même client, le même jour, de même durée n'est pas réinséré
-- (évite aussi de doubler un temps déjà saisi dans Agrafe, par exemple le 08/12) ; il passe en facturé et payé.

do $$
declare
  v_client uuid;
  v_espace uuid;
  v_user   uuid;
  v_n      int;
  v_saute  text;
begin
  -- Fiche par nom du client ou de ses entreprises ; s'il y en a plusieurs, celle qui a le plus de temps
  select c.id, c.espace_id into v_client, v_espace
    from public.clients c
   where c.deleted_at is null
     and (c.nom ilike '%sarda%' or exists (
           select 1 from public.entreprises e
            where e.client_id = c.id and e.deleted_at is null and e.nom ilike '%clos valentine%'))
   order by (select count(*) from public.temps t where t.client_id = c.id and t.deleted_at is null) desc,
            (c.archived_at is null) desc, c.created_at
   limit 1;
  if v_client is null then raise exception 'Client Jean-Adrien Sarda introuvable'; end if;
  raise notice 'Jean-Adrien Sarda : fiche %', v_client;

  select user_id into v_user from public.membres where espace_id = v_espace;
  get diagnostics v_n = row_count;
  if v_n <> 1 then raise exception 'Espace avec % membres : personne à qui attribuer les temps', v_n; end if;

  create temp table reprise on commit drop as
  with lignes (ordre, jour, duree, note) as (values
    (1,  '2026-07-27', '00:05:42', 'Distillerie pour vin impropre à la consommation'),
    (2,  '2026-07-30', '00:13:00', 'Tél Dorothée Paillard pour convenir d''un rdv'),
    (3,  '2026-07-30', '00:15:18', 'Tél faire le point'),
    (4,  '2026-07-31', '00:40:35', 'Point projet vinif prestations'),
    (5,  '2026-07-31', '00:03:14', 'Plan de cave envoyé aux douanes'),
    (6,  '2026-09-10', '00:35:30', 'Déclarations d''inventaire, DRM'),
    (7,  '2026-12-01', '00:11:49', 'Point sur les volumes à saisir en DRM'),
    (8,  '2026-12-01', '01:19:00', 'Calcul du total à rentrer dans la DRM par rapport au stock'),
    (9,  '2026-12-02', '00:07:03', 'DRM'),
    (10, '2026-12-03', '00:07:48', 'DRM'),
    (11, '2026-12-08', '00:04:12', 'DRM JA')
  )
  select l.ordre, l.note, l.duree::interval as duree,
         ((l.jour || ' 09:00')::timestamp at time zone 'Europe/Paris')
           + coalesce(sum(l.duree::interval) over (partition by l.jour order by l.ordre
                      rows between unbounded preceding and 1 preceding), interval '0') as debut
    from lignes l;

  select string_agg(to_char(r.debut at time zone 'Europe/Paris', 'DD/MM') || ' ' || r.note, ' ; ' order by r.ordre)
    into v_saute
    from reprise r
   where exists (
     select 1 from public.temps t
      where t.client_id = v_client and t.deleted_at is null and t.fin is not null
        and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
        and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1);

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
  if v_saute is not null then
    -- Ceux déjà présents sont payés eux aussi : on met leur statut à jour
    update public.temps t set facturable = true, facture = true, paye = true
      from reprise r
     where t.client_id = v_client and t.deleted_at is null and t.fin is not null
       and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
       and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1
       and not (t.facture and t.paye);
    get diagnostics v_n = row_count;
    raise notice 'Déjà présents, non ajoutés : % (statut mis à jour : %)', v_saute, v_n;
  end if;
end;
$$;

-- Contrôle : attendu 11 temps, total 03:43:11, tous facturés et payés
select count(*) as temps,
       justify_hours(sum(t.fin - t.debut)) as total,
       count(*) filter (where t.facture and t.paye) as factures_et_payes
  from public.temps t
  join public.clients c on c.id = t.client_id
 where t.deleted_at is null
   and (c.nom ilike '%sarda%' or exists (
         select 1 from public.entreprises e
          where e.client_id = c.id and e.deleted_at is null and e.nom ilike '%clos valentine%'))
   and t.debut >= '2026-07-27 00:00+02' and t.debut < '2026-12-09 00:00+01';
