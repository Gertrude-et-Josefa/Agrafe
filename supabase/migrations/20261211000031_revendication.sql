-- =====================================================================
-- Agrafe : migration 31
-- Tâches spéciales du pack viticole : la Revendication.
-- * Référentiel : une règle par appellation et par déclaration (ODG,
--   échéance par rapport au millésime, mode), remplie depuis les cahiers
--   des charges, visible des seuls administrateurs.
-- * Cuvées : un ou plusieurs millésimes.
-- * Une entreprise à qui la tâche Revendication est assignée reçoit une tâche
--   par appellation de ses cuvées et par millésime, avec l'échéance de la règle
--   (sans règle : sans échéance, complétée dès que la règle existe).
-- Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.referentiel_declarations (
  id              uuid primary key default gen_random_uuid(),
  siqo            text,
  appellation     text not null,
  declaration     text not null default 'revendication' check (declaration in ('revendication', 'conditionnement', 'transaction_vrac')),
  odg             text,
  echeance_jour   smallint check (echeance_jour between 1 and 31),
  echeance_mois   smallint check (echeance_mois between 1 and 12),
  decalage_annee  smallint not null default 0,   -- N+k : année de l'échéance par rapport au millésime
  mode            text not null default 'une_fois' check (mode in ('une_fois', 'au_fil')),
  source          text,                          -- article du cahier des charges
  lien            text,
  mis_a_jour      timestamptz not null default now(),
  unique (siqo, appellation, declaration)
);
alter table public.referentiel_declarations enable row level security;
drop policy if exists lecture on public.referentiel_declarations;
create policy lecture on public.referentiel_declarations for select to authenticated using (public.est_administrateur());
grant select on public.referentiel_declarations to authenticated;
revoke all on public.referentiel_declarations from anon;

alter table public.cuvees add column if not exists millesimes integer[] not null default '{}';

alter table public.taches_catalogue add column if not exists special text;
alter table public.taches_catalogue drop constraint if exists taches_catalogue_special_check;
alter table public.taches_catalogue add constraint taches_catalogue_special_check check (special is null or special in ('revendication'));

alter table public.taches add column if not exists assignation_speciale uuid references public.taches_assignees (id) on delete set null;
alter table public.taches add column if not exists appellation text;
alter table public.taches add column if not exists millesime integer;
create unique index if not exists taches_une_par_appellation_millesime
  on public.taches (assignation_speciale, appellation, millesime) where assignation_speciale is not null;

-- Valeur d'une colonne (par sa clé) dans une ligne de base
create or replace function public._valeur_base(p_ligne uuid, p_cle text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select l.valeurs ->> c.id::text
    from bases_lignes l
    join bases_colonnes c on c.onglet_id = l.onglet_id and c.cle = p_cle and c.deleted_at is null
   where l.id = p_ligne
   limit 1;
$$;
revoke all on function public._valeur_base(uuid, text) from public, anon, authenticated;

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
  n int := 0;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  select id into v_statut from statuts_taches where espace_id = p_espace and cle = 'a_faire' and deleted_at is null;

  for a in
    select ta.*, c.nom as nom_tache, c.special
      from taches_assignees ta
      join taches_catalogue c on c.id = ta.catalogue_id
     where ta.espace_id = p_espace and ta.deleted_at is null
       and c.deleted_at is null and c.archived_at is null and c.special = 'revendication'
  loop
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
      select * into r from referentiel_declarations d
       where d.declaration = 'revendication' and d.appellation = p.appellation
         and d.siqo is not distinct from p.siqo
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

-- Tâches au mois : mois sans échéance (« sauf août »)
alter table public.taches_catalogue add column if not exists mois_exclus smallint[] not null default '{}';

create or replace function public.generer_taches(p_espace uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  a record;
  v_pas interval;
  v_base date;
  v_date date;
  v_limite date := current_date + interval '12 months';
  v_statut uuid;
  k int;
  v_compte int;
  n int := 0;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  perform installer_statuts(p_espace);
  select id into v_statut from statuts_taches where espace_id = p_espace and cle = 'a_faire' and deleted_at is null;

  for a in
    select ta.*, c.nom, c.recurrente, c.frequence, c.intervalle, c.fin_type, c.fin_date, c.fin_nombre, c.jour_mois, c.mois_annee, c.mois_exclus
      from taches_assignees ta
      join taches_catalogue c on c.id = ta.catalogue_id
     where ta.espace_id = p_espace and ta.deleted_at is null
       and c.deleted_at is null and c.archived_at is null
       and c.special is null   -- les tâches spéciales ont leur propre génération
  loop
    if not a.recurrente then
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, a.premiere_echeance, v_statut)
      on conflict (assignation_id, echeance) where assignation_id is not null
      do update set deleted_at = null, replanifiee = false, nom = excluded.nom
        where taches.replanifiee;
      continue;
    end if;
    v_pas := case a.frequence when 'jour' then interval '1 day' when 'semaine' then interval '7 days'
                              when 'mois' then interval '1 month' else interval '1 year' end;
    k := 0;
    v_compte := 0;
    loop
      v_base := (a.premiere_echeance + (v_pas * (k * a.intervalle)))::date;
      v_date := v_base;
      -- « le N du mois » : ramené au dernier jour pour les mois plus courts
      if a.frequence = 'annee' and a.mois_annee is not null then
        -- « tous les ans le JJ/MM »
        v_base := make_date(extract(year from v_base)::int, a.mois_annee::int, 1);
      end if;
      if a.jour_mois is not null and a.frequence in ('mois', 'annee') then
        v_date := make_date(extract(year from v_base)::int, extract(month from v_base)::int,
                    least(a.jour_mois::int, extract(day from (date_trunc('month', v_base) + interval '1 month - 1 day'))::int));
      elsif a.frequence = 'annee' and a.mois_annee is not null then
        v_date := v_base;
      end if;
      k := k + 1;
      exit when k > 1000;
      continue when v_date < a.premiere_echeance;   -- jamais avant la première échéance choisie
      exit when v_date > v_limite;
      exit when a.fin_type = 'date' and a.fin_date is not null and v_date > a.fin_date;
      exit when a.fin_le is not null and v_date > a.fin_le;   -- fin propre à cette entreprise
      exit when a.fin_type = 'nombre' and a.fin_nombre is not null and v_compte >= a.fin_nombre;
      if a.frequence = 'mois' and extract(month from v_date)::smallint = any (a.mois_exclus) then
        -- mois exclu : l'échéance déjà prévue et pas commencée part à la corbeille
        update taches set deleted_at = now()
         where assignation_id = a.id and echeance = v_date and deleted_at is null
           and fait_le is null and statut_id is not distinct from v_statut
           and not exists (select 1 from temps where temps.tache_id = taches.id and temps.deleted_at is null);
        continue;
      end if;
      v_compte := v_compte + 1;
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, v_date, v_statut)
      on conflict (assignation_id, echeance) where assignation_id is not null
      do update set deleted_at = null, replanifiee = false, nom = excluded.nom, statut_id = excluded.statut_id
        where taches.replanifiee;
      if found then n := n + 1; end if;
    end loop;
  end loop;
  return n + generer_speciales(p_espace);
end;
$$;

-- Les tâches spéciales peuvent être modifiées comme les autres : la vérification de cohérence suit
create or replace function public.verifier_assignation_tache()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.assignation_speciale is not null and not exists (select 1 from taches_assignees where id = new.assignation_speciale and espace_id = new.espace_id) then
    raise exception 'Assignation inconnue dans cet espace';
  end if;
  if new.assignation_id is not null and not exists (select 1 from taches_assignees where id = new.assignation_id and espace_id = new.espace_id) then
    raise exception 'Assignation inconnue dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence_assignation on public.taches;
create trigger coherence_assignation before insert or update of assignation_id, assignation_speciale on public.taches
  for each row execute function public.verifier_assignation_tache();
