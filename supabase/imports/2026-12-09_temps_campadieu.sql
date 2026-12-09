-- Agrafe : reprise des temps de Jules Campadieu (export Toggl), octobre à décembre 2026 (7 temps).
-- Statut : facturable, facturé, non payé. Heures de Paris, heure de début à la minute (Toggl), durée exacte.
-- Rejouable sans doublon : un temps du même client, le même jour, de même durée n'est pas réinséré ;
-- s'il était déjà saisi dans Agrafe, il passe en facturé.

do $$
declare
  v_client uuid;
  v_espace uuid;
  v_user   uuid;
  v_n      int;
  v_saute  text;
begin
  select c.id, c.espace_id into v_client, v_espace
    from public.clients c
   where c.deleted_at is null
     and (c.nom ilike '%campadieu%' or exists (
           select 1 from public.entreprises e
            where e.client_id = c.id and e.deleted_at is null and e.nom ilike '%campadieu%'))
   order by (select count(*) from public.temps t where t.client_id = c.id and t.deleted_at is null) desc,
            (c.archived_at is null) desc, c.created_at
   limit 1;
  if v_client is null then raise exception 'Client Jules Campadieu introuvable'; end if;
  raise notice 'Jules Campadieu : fiche %', v_client;

  select user_id into v_user from public.membres where espace_id = v_espace;
  get diagnostics v_n = row_count;
  if v_n <> 1 then raise exception 'Espace avec % membres : personne à qui attribuer les temps', v_n; end if;

  create temp table reprise on commit drop as
  select l.ordre, l.note, l.duree::interval as duree,
         (l.debut::timestamp at time zone 'Europe/Paris') as debut
    from (values
      (1, '2026-10-05 17:53', '00:15:00', 'DRM du mois (solder volume)'),
      (2, '2026-11-07 16:19', '00:15:00', 'DRM du mois'),
      (3, '2026-12-01 11:11', '00:15:02', 'Préparation DV (saisie en brouillon + mail de confirmation)'),
      (4, '2026-12-01 15:09', '00:04:16', 'Vérification car VDN et NV incompatibles ? Tél bureau + tél Clément : message répondeur Clément'),
      (5, '2026-12-01 15:51', '00:11:50', 'Refaire DV car Parcé ne peut pas acheter de VDN'),
      (6, '2026-12-03 09:55', '00:20:56', 'Tél + DV + DRM'),
      (7, '2026-12-03 10:31', '00:04:46', 'Demande douanes et mail récap')
    ) as l (ordre, debut, duree, note);

  -- Déjà présents dans Agrafe (même jour, même durée) : passés en facturé, pas réinsérés
  select string_agg(to_char(r.debut at time zone 'Europe/Paris', 'DD/MM') || ' ' || r.note, ' ; ' order by r.ordre)
    into v_saute
    from reprise r
   where exists (
     select 1 from public.temps t
      where t.client_id = v_client and t.deleted_at is null and t.fin is not null
        and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
        and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1);
  if v_saute is not null then
    update public.temps t set facturable = true, facture = true
      from reprise r
     where t.client_id = v_client and t.deleted_at is null and t.fin is not null
       and (t.debut at time zone 'Europe/Paris')::date = (r.debut at time zone 'Europe/Paris')::date
       and abs(extract(epoch from (t.fin - t.debut)) - extract(epoch from r.duree)) < 1
       and not t.facture;
    raise notice 'Déjà présents, non ajoutés : %', v_saute;
  end if;

  insert into public.temps (espace_id, user_id, client_id, entreprise_id, debut, fin, note, facturable, facture, paye, derniere_confirmation)
  select v_espace, v_user, v_client,
         coalesce(
           (to_jsonb(c) ->> 'entreprise_defaut_id')::uuid,
           (select e.id from public.entreprises e
             where e.client_id = c.id and e.deleted_at is null and e.archived_at is null
             order by e.created_at limit 1)),
         r.debut, r.debut + r.duree, r.note, true, true, false, r.debut + r.duree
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

-- Contrôle : les temps de Jules Campadieu du 05/10 au 03/12 (attendu au moins 7 facturés, 01:26:50)
select to_char(t.debut at time zone 'Europe/Paris', 'DD/MM/YYYY HH24:MI') as debut,
       to_char(t.fin - t.debut, 'HH24:MI:SS') as duree,
       t.note, t.facture, t.paye
  from public.temps t
  join public.clients c on c.id = t.client_id
 where t.deleted_at is null and c.nom ilike '%campadieu%'
   and t.debut >= '2026-10-05 00:00+02' and t.debut < '2026-12-04 00:00+01'
 order by t.debut;
