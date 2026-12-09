-- Agrafe : reprise des temps de novembre 2026 saisis dans l'ancienne application (12 temps).
-- À passer une seule fois dans le SQL Editor de Supabase. Rejouable sans doublon :
-- un temps déjà présent (même début, même client) n'est pas réinséré.
-- Statut : facturable, non facturé, non payé. Heures de Paris.

do $$
declare
  v_balmigere uuid;
  v_jacky     uuid;
  v_espace    uuid;
  v_user      uuid;
  v_n         int;
begin
  -- Jacky Jacob d'abord : il fixe l'espace de travail
  select count(distinct c.id), min(c.id::text)::uuid into v_n, v_jacky
    from public.clients c
    left join public.entreprises e on e.client_id = c.id and e.deleted_at is null
   where c.deleted_at is null
     and (c.nom ilike '%jacky%jacob%' or e.nom ilike '%jacky%jacob%');
  if v_n <> 1 then raise exception 'Client Jacky Jacob introuvable ou en double (% trouvé)', v_n; end if;
  select espace_id into v_espace from public.clients where id = v_jacky;

  -- Balmigère dans le même espace ; s'il y a plusieurs fiches, celle qui a le plus de temps
  select c.id into v_balmigere
    from public.clients c
   where c.deleted_at is null and c.espace_id = v_espace
     and (c.nom ilike '%balmig%' or exists (
           select 1 from public.entreprises e
            where e.client_id = c.id and e.deleted_at is null and e.nom ilike '%balmig%'))
   order by (select count(*) from public.temps t where t.client_id = c.id and t.deleted_at is null) desc,
            (c.archived_at is null) desc, c.created_at
   limit 1;
  if v_balmigere is null then raise exception 'Client Balmigère introuvable dans l''espace de Jacky Jacob'; end if;
  raise notice 'Balmigère : fiche %', v_balmigere;

  select user_id into v_user from public.membres where espace_id = v_espace;
  get diagnostics v_n = row_count;
  if v_n <> 1 then raise exception 'Espace avec % membres : personne à qui attribuer les temps', v_n; end if;

  with lignes (client, debut, duree, note) as (values
    ('B', '2026-11-02 08:48', '00:26:27', 'Traite, facture Oenopoly'),
    ('J', '2026-11-02 10:02', '01:00:00', 'Jacky tél mise au point'),
    ('B', '2026-11-02 15:45', '00:38:09', 'J-10 (Fabienne, Chambre d''agri, CA)'),
    ('B', '2026-11-02 16:39', '00:32:23', 'Facturation électronique EI et Cerobal vs cabinet comptable et PA'),
    ('J', '2026-11-03 10:02', '01:52:27', 'Point tél JJ création nouvelle structure, tél Adrien fonctionnement, tél douanes et mail douane'),
    ('B', '2026-11-03 15:20', '00:29:16', 'DAE en urgence'),
    ('B', '2026-11-04 10:44', '00:29:30', 'Point (stocks, factures)'),
    ('B', '2026-11-05 14:00', '01:00:49', 'Facture sur bon de commande, problème logiciel'),
    ('B', '2026-11-06 15:00', '00:35:03', 'Facturations x2'),
    ('B', '2026-11-09 15:16', '00:47:15', 'AR 124 hl vins'),
    ('B', '2026-11-12 09:04', '00:51:09', 'Relance client DAE émis incomplet et saisie DAE courant + mails bouteilles chinées'),
    ('B', '2026-11-12 16:37', '01:00:00', 'Point (compta, traite, facturation…) + mail stratégie + mail CA + agenda factures + DAE émis incomplet')
  ),
  pretes as (
    select case l.client when 'B' then v_balmigere else v_jacky end as client_id,
           (l.debut::timestamp at time zone 'Europe/Paris') as debut,
           l.duree::interval as duree,
           l.note
      from lignes l
  )
  insert into public.temps (espace_id, user_id, client_id, entreprise_id, debut, fin, note, facturable, facture, paye, derniere_confirmation)
  select v_espace, v_user, p.client_id,
         coalesce(
           (to_jsonb(c) ->> 'entreprise_defaut_id')::uuid,
           (select e.id from public.entreprises e
             where e.client_id = c.id and e.deleted_at is null and e.archived_at is null
             order by e.created_at limit 1)
         ),
         p.debut, p.debut + p.duree, p.note, true, false, false, p.debut + p.duree
    from pretes p
    join public.clients c on c.id = p.client_id
   where not exists (
     select 1 from public.temps t
      where t.espace_id = v_espace and t.client_id = p.client_id
        and t.debut = p.debut and t.deleted_at is null
   );
  get diagnostics v_n = row_count;
  raise notice '% temps ajoutés', v_n;
end;
$$;

-- Contrôle : attendu 12 temps, total 09:42:28 (Maison Balmigère 06:50:01, Jacky Jacob 02:52:27)
select c.nom as client,
       count(*) as temps,
       justify_hours(sum(t.fin - t.debut)) as total
  from public.temps t
  join public.clients c on c.id = t.client_id
 where t.deleted_at is null
   and t.debut >= '2026-11-02 00:00+01' and t.debut < '2026-11-13 00:00+01'
   and t.note in (
     'Traite, facture Oenopoly', 'Jacky tél mise au point', 'J-10 (Fabienne, Chambre d''agri, CA)',
     'Facturation électronique EI et Cerobal vs cabinet comptable et PA',
     'Point tél JJ création nouvelle structure, tél Adrien fonctionnement, tél douanes et mail douane',
     'DAE en urgence', 'Point (stocks, factures)', 'Facture sur bon de commande, problème logiciel',
     'Facturations x2', 'AR 124 hl vins',
     'Relance client DAE émis incomplet et saisie DAE courant + mails bouteilles chinées',
     'Point (compta, traite, facturation…) + mail stratégie + mail CA + agenda factures + DAE émis incomplet')
 group by rollup (c.nom)
 order by c.nom nulls last;
