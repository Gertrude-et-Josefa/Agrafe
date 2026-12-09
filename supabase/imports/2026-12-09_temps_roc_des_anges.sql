-- Agrafe : reprise des temps Roc des Anges (Thibault), certification bio, du 02/11 au 26/11/2026.
-- Répartition : SARL = facture n°17 (28,3 h), SCEA = facture n°19 (31,9 h).
-- Statut : facturable, facturé, non payé ; « Vinotel + dépôt échantillons » : non facturable.
-- Le relevé ne donne pas les heures : chaque journée commence à 09:00 et les temps s'enchaînent.
-- Rejouable sans doublon : un temps du même client au même début n'est pas réinséré.

do $$
declare
  v_sarl_ent  uuid; v_sarl_cli uuid;
  v_scea_ent  uuid; v_scea_cli uuid;
  v_espace    uuid; v_espace2 uuid;
  v_user      uuid;
  v_n         int;
begin
  -- Entreprises SARL et SCEA ; s'il y a plusieurs fiches, celle qui a le plus de temps
  select e.id, e.client_id, e.espace_id into v_sarl_ent, v_sarl_cli, v_espace
    from public.entreprises e
   where e.deleted_at is null and e.nom ilike '%sarl%' and e.nom ilike '%roc%ange%'
   order by (select count(*) from public.temps t where t.entreprise_id = e.id and t.deleted_at is null) desc, e.created_at
   limit 1;
  if v_sarl_ent is null then raise exception 'Entreprise SARL Maison Roc des Anges introuvable'; end if;

  select e.id, e.client_id, e.espace_id into v_scea_ent, v_scea_cli, v_espace2
    from public.entreprises e
   where e.deleted_at is null and e.nom ilike '%scea%' and e.nom ilike '%roc%ange%' and e.espace_id = v_espace
   order by (select count(*) from public.temps t where t.entreprise_id = e.id and t.deleted_at is null) desc, e.created_at
   limit 1;
  if v_scea_ent is null then raise exception 'Entreprise SCEA Roc des Anges introuvable dans le même espace'; end if;
  raise notice 'SARL : entreprise %, SCEA : entreprise %', v_sarl_ent, v_scea_ent;

  select user_id into v_user from public.membres where espace_id = v_espace;
  get diagnostics v_n = row_count;
  if v_n <> 1 then raise exception 'Espace avec % membres : personne à qui attribuer les temps', v_n; end if;

  create temp table reprise on commit drop as
  with lignes (ordre, jour, duree, societe, facturable, note) as (values
    (1,  '2026-11-02', '00:20:01', 'SCEA', true,  'Certif'),
    (2,  '2026-11-02', '00:00:43', 'SCEA', true,  'Visio Arnaud point certif'),
    (3,  '2026-11-09', '03:48:28', 'SCEA', true,  'Visite domaine, certification bio sur place (déplacement offert)'),
    (4,  '2026-11-10', '00:52:27', 'SCEA', true,  'Certif'),
    (5,  '2026-11-10', '03:35:16', 'SCEA', true,  'Visite domaine, certification bio sur place (déplacement offert)'),
    (6,  '2026-11-12', '01:33:09', 'SARL', true,  'Mails et début travail SARL'),
    (7,  '2026-11-12', '02:41:54', 'SARL', true,  'Traça SARL'),
    (8,  '2026-11-12', '00:58:14', 'SCEA', true,  'Traça SCEA'),
    (9,  '2026-11-13', '00:36:11', 'SCEA', true,  'Traça SCEA'),
    (10, '2026-11-13', '03:59:51', 'SCEA', true,  'Traça SCEA (tél Arnaud, tour de cave, point global)'),
    (11, '2026-11-16', '03:25:47', 'SCEA', true,  'Finalisation certificat'),
    (12, '2026-11-16', '08:02:15', 'SCEA', true,  'Visite domaine, certification bio sur place (déplacement offert)'),
    (13, '2026-11-17', '04:31:00', 'SARL', true,  'Jour J certification sur place (déplacement offert)'),
    (14, '2026-11-19', '01:18:35', 'SCEA', true,  'Fiche adhérent et non adhérent + point sur CDC'),
    (15, '2026-11-19', '00:21:41', 'SARL', true,  'Point Arnaud document Biodyvin à remplir'),
    (16, '2026-11-23', '07:10:00', 'SARL', true,  'Certif Biodyvin sur place (déplacement offert)'),
    (17, '2026-11-24', '00:30:00', 'SARL', true,  'Fin traça'),
    (18, '2026-11-24', '00:39:36', 'SARL', true,  'Saisie traça'),
    (19, '2026-11-24', '02:20:16', 'SARL', true,  'Traça SARL'),
    (20, '2026-11-24', '01:00:00', 'SCEA', false, 'Vinotel + dépôt échantillons labo Rivesaltes ICV (prestation offerte)'),
    (21, '2026-11-25', '03:05:39', 'SCEA', true,  'Finalisation traça sur place (déplacement offert)'),
    (22, '2026-11-25', '02:52:00', 'SARL', true,  'Saisie cahier de cave (part SARL)'),
    (23, '2026-11-25', '01:50:00', 'SCEA', true,  'Saisie cahier de cave (part SCEA)'),
    (24, '2026-11-26', '05:38:24', 'SARL', true,  'Audit jour J (fin 12h30)')
  )
  select l.ordre, l.note, l.facturable, l.duree::interval as duree,
         case l.societe when 'SARL' then v_sarl_cli else v_scea_cli end as client_id,
         case l.societe when 'SARL' then v_sarl_ent else v_scea_ent end as entreprise_id,
         ((l.jour || ' 09:00')::timestamp at time zone 'Europe/Paris')
           + coalesce(sum(l.duree::interval) over (partition by l.jour order by l.ordre
                      rows between unbounded preceding and 1 preceding), interval '0') as debut
    from lignes l;

  insert into public.temps (espace_id, user_id, client_id, entreprise_id, debut, fin, note, facturable, facture, paye, derniere_confirmation)
  select v_espace, v_user, r.client_id, r.entreprise_id, r.debut, r.debut + r.duree, r.note,
         r.facturable, r.facturable, false, r.debut + r.duree
    from reprise r
   where not exists (
     select 1 from public.temps t
      where t.client_id = r.client_id and t.debut = r.debut and t.deleted_at is null)
   order by r.ordre;
  get diagnostics v_n = row_count;
  raise notice '% temps ajoutés', v_n;
end;
$$;

-- Contrôle : attendu SARL 10 temps, 28:18:00 facturés ; SCEA 14 temps, 31:53:27 facturés + 1:00:00 non facturable
select e.nom as entreprise,
       count(*) as temps,
       (select to_char(floor(x / 3600), 'FM00') || ':' || to_char(floor(x::numeric % 3600 / 60), 'FM00') || ':' || to_char(x::numeric % 60, 'FM00')
          from (select extract(epoch from sum(t.fin - t.debut) filter (where t.facture))::bigint as x) z) as factures,
       (select to_char(floor(x / 3600), 'FM00') || ':' || to_char(floor(x::numeric % 3600 / 60), 'FM00') || ':' || to_char(x::numeric % 60, 'FM00')
          from (select extract(epoch from sum(t.fin - t.debut) filter (where not t.facturable))::bigint as x) z) as non_facturable
  from public.temps t
  join public.entreprises e on e.id = t.entreprise_id
 where t.deleted_at is null
   and e.nom ilike '%roc%ange%'
   and t.debut >= '2026-11-02 00:00+01' and t.debut < '2026-11-27 00:00+01'
 group by e.nom
 order by e.nom;
