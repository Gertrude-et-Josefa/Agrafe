-- Agrafe : reprise de la facture F-2026-0003 de Jean-Adrien Sarda (23/07/2026, 3,5 h, payée le 24/07/2026).
-- La facture ne donne pas le détail : un seul temps de 03:30:00 le 23/07, de 09:00 à 12:30.
-- Statut : facturable, facturé, payé. Rejouable sans doublon.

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
  select 1 as ordre,
         'Accompagnement dans la gestion des déclarations : vérification et validation de la DAI de l''exercice précédent, DRM d''août 2025 à juin 2026 (dont déclarations mensuelles sans mouvement), régularisation des sorties 2025 et 2026, intégration de la récolte 2025 dans la DRM de décembre 2025'::text as note,
         interval '03:30:00' as duree,
         ('2026-07-23 09:00'::timestamp at time zone 'Europe/Paris') as debut;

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

-- Contrôle : attendu 1 temps le 23/07, 03:30:00, facturé et payé
select to_char(t.debut at time zone 'Europe/Paris', 'DD/MM/YYYY HH24:MI') as debut,
       to_char(t.fin - t.debut, 'HH24:MI:SS') as duree,
       t.facture, t.paye
  from public.temps t
  join public.clients c on c.id = t.client_id
 where t.deleted_at is null
   and (c.nom ilike '%sarda%' or exists (
         select 1 from public.entreprises e
          where e.client_id = c.id and e.deleted_at is null and e.nom ilike '%clos valentine%'))
   and t.debut >= '2026-07-23 00:00+02' and t.debut < '2026-07-24 00:00+02';
