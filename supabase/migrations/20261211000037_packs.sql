-- Packs régionaux : un pack regroupe des vignobles ; seule l'administratrice les active pour un espace.
-- Le référentiel viticole reçoit le vignoble. Les déclarations d'un pack sont lisibles par les espaces qui l'ont.
-- Rejouable.

alter table public.referentiel_viticole add column if not exists vignoble text;

create table if not exists public.packs (
  code        text primary key,
  nom         text not null,
  vignobles   text[] not null default '{}',
  created_at  timestamptz not null default now()
);
alter table public.packs enable row level security;
drop policy if exists lecture on public.packs;
create policy lecture on public.packs for select to authenticated using (true);
drop policy if exists ecriture on public.packs;
create policy ecriture on public.packs for all to authenticated using (public.est_administrateur()) with check (public.est_administrateur());
grant select, insert, update on public.packs to authenticated;
revoke all on public.packs from anon;

insert into public.packs (code, nom, vignobles)
values ('66', 'Roussillon', '{Roussillon,Languedoc-Roussillon,Vin de France}')
on conflict (code) do update set nom = excluded.nom, vignobles = excluded.vignobles;

-- Packs actifs d'un espace : modifiables par l'administratrice seulement
alter table public.espaces add column if not exists packs text[] not null default '{}';

create or replace function public._garde_packs()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  -- (les migrations et le service passent ; un utilisateur connecté doit être administratrice)
  if new.packs is distinct from old.packs and current_user = 'authenticated' and not public.est_administrateur() then
    raise exception 'Seule l''administratrice active les packs';
  end if;
  return new;
end;
$$;
drop trigger if exists garde_packs on public.espaces;
create trigger garde_packs before update of packs on public.espaces
  for each row execute function public._garde_packs();

-- Liste des espaces pour l'administration
create or replace function public.espaces_administration()
returns table (id uuid, nom text, type text, pack text, packs text[], created_at timestamptz)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.est_administrateur() then
    raise exception 'Accès refusé';
  end if;
  return query
    select e.id, e.nom, e.type, e.pack, e.packs, e.created_at
      from espaces e where e.deleted_at is null order by e.nom;
end;
$$;
revoke all on function public.espaces_administration() from public, anon;
grant execute on function public.espaces_administration() to authenticated;

create or replace function public.definir_packs(p_espace uuid, p_packs text[])
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.est_administrateur() then
    raise exception 'Accès refusé';
  end if;
  if exists (select 1 from unnest(coalesce(p_packs, '{}')) c where c not in (select code from packs)) then
    raise exception 'Pack inconnu';
  end if;
  update espaces set packs = coalesce(p_packs, '{}') where id = p_espace and deleted_at is null;
  if not found then
    raise exception 'Espace inconnu';
  end if;
end;
$$;
revoke all on function public.definir_packs(uuid, text[]) from public, anon;
grant execute on function public.definir_packs(uuid, text[]) to authenticated;

-- Déclarations : l'administratrice voit tout, un espace voit celles de ses packs
drop policy if exists lecture on public.referentiel_declarations;
create policy lecture on public.referentiel_declarations for select to authenticated
  using (public.est_administrateur()
         or exists (select 1 from espaces e
                     where e.deleted_at is null and referentiel_declarations.pack = any(e.packs) and public.est_membre(e.id)));

-- Rappels par mail (Brevo) au prestataire : déclarations à échéance dans 15 jours, un seul envoi par tâche
alter table public.taches add column if not exists rappel_envoye_le timestamptz;

create or replace function public.taches_a_rappeler()
returns table (tache_id uuid, espace text, email text, prenom text, tache text, echeance date, client text, entreprise text)
language sql
stable
security definer
set search_path = public
as $$
  select t.id, e.nom, p.email, split_part(coalesce(p.nom, ''), ' ', 1), t.nom, t.echeance, c.nom, en.nom
    from taches t
    join taches_catalogue tc on tc.id = t.catalogue_id and tc.special is not null
    join espaces e on e.id = t.espace_id and e.deleted_at is null and e.type = 'prestataire'   -- prestataires seulement, jamais les clients
    join membres m on m.espace_id = t.espace_id
    join profils p on p.id = m.user_id
    left join clients c on c.id = t.client_id
    left join entreprises en on en.id = t.entreprise_id
   where t.deleted_at is null and t.fait_le is null and t.rappel_envoye_le is null
     and t.echeance between current_date and current_date + 15
   order by p.email, t.echeance;
$$;
revoke all on function public.taches_a_rappeler() from public, anon, authenticated;
grant execute on function public.taches_a_rappeler() to service_role;

create or replace function public.marquer_rappels(p_ids uuid[])
returns void
language sql
security definer
set search_path = public
as $$
  update taches set rappel_envoye_le = now() where id = any(p_ids) and rappel_envoye_le is null;
$$;
revoke all on function public.marquer_rappels(uuid[]) from public, anon, authenticated;
grant execute on function public.marquer_rappels(uuid[]) to service_role;

-- Revendication : seules les déclarations des packs de l'espace comptent
create or replace function public.generer_speciales(p_espace uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  a record;
  p record;
  r record;
  v_statut uuid;
  v_ech date;
  v_packs text[];
  n int := 0;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  select coalesce(packs, '{}') into v_packs from espaces where id = p_espace;
  select id into v_statut from statuts_taches where espace_id = p_espace and cle = 'a_faire' and deleted_at is null;

  for a in
    select ta.*, c.nom as nom_tache, c.special
      from taches_assignees ta
      join taches_catalogue c on c.id = ta.catalogue_id
     where ta.espace_id = p_espace and ta.deleted_at is null
       and c.deleted_at is null and c.archived_at is null and c.special in ('revendication', 'identification')
  loop
    -- Identification : une seule tâche, sans échéance (jamais recréée si supprimée)
    if a.special = 'identification' then
      if not exists (select 1 from taches where assignation_speciale = a.id) then
        insert into taches (espace_id, catalogue_id, assignation_speciale, client_id, entreprise_id, nom, statut_id)
        values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom_tache, v_statut);
        n := n + 1;
      end if;
      continue;
    end if;
    -- une tâche par appellation des cuvées de l'entreprise et par millésime
    for p in
      select distinct _valeur_base(cu.appellation_id, 'siqo') as siqo,
                      _valeur_base(cu.appellation_id, 'appellation') as appellation,
                      m as millesime
        from cuvees cu, unnest(cu.millesimes) m
       where cu.entreprise_id = a.entreprise_id and cu.deleted_at is null and cu.archived_at is null
         and cu.appellation_id is not null
    loop
      continue when p.appellation is null or p.millesime is null;
      -- date fixe de revendication : portée « Toutes » d'abord, puis cahier des charges, puis la plus proche
      select * into r from referentiel_declarations d
       where d.declaration = 'revendication' and _norm(d.appellation) = _norm(p.appellation)
         and (d.siqo is null or p.siqo is null or d.siqo = p.siqo)
         and d.echeance_jour is not null and d.echeance_mois is not null and d.annee_libelle is null
         and (d.pack is null or d.pack = any(v_packs))
       order by (d.portee = 'Toutes') desc, (d.origine = 'Cahier des charges') desc, d.decalage_annee, d.echeance_mois, d.echeance_jour
       limit 1;
      v_ech := null;
      if found and r.echeance_jour is not null and r.echeance_mois is not null then
        v_ech := make_date(p.millesime + r.decalage_annee, r.echeance_mois,
                   least(r.echeance_jour::int, extract(day from (make_date(p.millesime + r.decalage_annee, r.echeance_mois, 1) + interval '1 month - 1 day'))::int));
      end if;
      continue when a.fin_le is not null and v_ech is not null and v_ech > a.fin_le;
      insert into taches (espace_id, catalogue_id, assignation_speciale, client_id, entreprise_id, nom, echeance, statut_id, appellation, millesime)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id,
              concat_ws(' ', a.nom_tache, p.siqo, p.appellation, p.millesime::text), v_ech, v_statut, p.appellation, p.millesime)
      on conflict (assignation_speciale, appellation, millesime) where assignation_speciale is not null
      do update set echeance = coalesce(taches.echeance, excluded.echeance)
        where taches.echeance is null and excluded.echeance is not null and taches.fait_le is null and taches.deleted_at is null;
      if found then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end;
$$;
revoke all on function public.generer_speciales(uuid) from public, anon;
grant execute on function public.generer_speciales(uuid) to authenticated;

-- Données : aucune ici. Elles seront chargées après validation du référentiel (supabase/donnees/declarations_sql.py).
