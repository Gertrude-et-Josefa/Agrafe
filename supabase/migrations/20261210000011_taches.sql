-- =====================================================================
-- Agrafe : migration 11, module Tâches
-- Statuts, catalogue de tâches, assignations aux entreprises, occurrences
-- (12 mois d'avance pour les récurrentes), choses à faire, fichiers
-- (justificatifs) et stockage. Migration additive et rejouable.
-- Seul ajout côté temps : une colonne tache_id facultative.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------
create table if not exists public.statuts_taches (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  nom         text not null check (length(trim(nom)) > 0),
  cle         text check (cle in ('a_faire', 'en_cours', 'en_attente', 'faite')),
  termine     boolean not null default false,
  ordre       integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  archived_at timestamptz,
  deleted_at  timestamptz
);
create index if not exists statuts_par_espace on public.statuts_taches (espace_id) where deleted_at is null;
create unique index if not exists statuts_cle_unique on public.statuts_taches (espace_id, cle) where cle is not null and deleted_at is null;

create table if not exists public.taches_catalogue (
  id                        uuid primary key default gen_random_uuid(),
  espace_id                 uuid not null references public.espaces (id) on delete cascade,
  nom                       text not null check (length(trim(nom)) > 0),
  recurrente                boolean not null default false,
  frequence                 text not null default 'mois' check (frequence in ('jour', 'semaine', 'mois', 'annee')),
  intervalle                integer not null default 1 check (intervalle between 1 and 60),
  fin_type                  text not null default 'jamais' check (fin_type in ('jamais', 'date', 'nombre')),
  fin_date                  date,
  fin_nombre                integer check (fin_nombre is null or fin_nombre > 0),
  periode                   text not null default 'aucune' check (periode in ('aucune', 'echeance', 'precedente')),
  anticipation_jours        integer not null default 7 check (anticipation_jours between 0 and 365),
  comptage                  text not null default 'reel' check (comptage in ('reel', 'forfait')),
  duree_forfait_min         integer check (duree_forfait_min is null or duree_forfait_min > 0),
  justificatif_obligatoire  boolean not null default false,
  commandable               boolean not null default false,
  ordre                     integer not null default 0,
  created_at                timestamptz not null default now(),
  updated_at                timestamptz not null default now(),
  archived_at               timestamptz,
  deleted_at                timestamptz
);
create index if not exists catalogue_par_espace on public.taches_catalogue (espace_id) where deleted_at is null;

create table if not exists public.taches_assignees (
  id                uuid primary key default gen_random_uuid(),
  espace_id         uuid not null references public.espaces (id) on delete cascade,
  catalogue_id      uuid not null references public.taches_catalogue (id) on delete cascade,
  client_id         uuid not null references public.clients (id) on delete cascade,
  entreprise_id     uuid references public.entreprises (id) on delete cascade,
  premiere_echeance date not null,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz
);
create index if not exists assignees_par_espace on public.taches_assignees (espace_id) where deleted_at is null;

create table if not exists public.taches (
  id              uuid primary key default gen_random_uuid(),
  espace_id       uuid not null references public.espaces (id) on delete cascade,
  catalogue_id    uuid references public.taches_catalogue (id) on delete set null,
  assignation_id  uuid references public.taches_assignees (id) on delete set null,
  client_id       uuid references public.clients (id) on delete cascade,
  entreprise_id   uuid references public.entreprises (id) on delete cascade,
  nom             text not null check (length(trim(nom)) > 0),
  echeance        date,
  statut_id       uuid references public.statuts_taches (id) on delete set null,
  origine         text not null default 'prestataire' check (origine in ('prestataire', 'client')),
  demande_client  boolean not null default false,  -- commandée par le client, pas encore prise en charge
  provisoire      boolean not null default false,  -- faite, justificatif obligatoire pas encore déposé
  fait_le         timestamptz,
  temps_id        uuid references public.temps (id) on delete set null,
  note            text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz
);
create index if not exists taches_par_espace on public.taches (espace_id, echeance) where deleted_at is null;
create unique index if not exists taches_une_par_echeance on public.taches (assignation_id, echeance) where assignation_id is not null;

create table if not exists public.choses_a_faire (
  id            uuid primary key default gen_random_uuid(),
  espace_id     uuid not null references public.espaces (id) on delete cascade,
  titre         text not null check (length(trim(titre)) > 0),
  client_id     uuid references public.clients (id) on delete cascade,
  entreprise_id uuid references public.entreprises (id) on delete cascade,
  echeance      date,
  fait_le       timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists choses_par_espace on public.choses_a_faire (espace_id) where deleted_at is null;

-- Fichiers déposés (justificatifs ; plus tard pièces jointes des messages)
create table if not exists public.fichiers (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  chemin      text not null unique,          -- <espace_id>/<id>/<nom> dans le stockage « fichiers »
  nom         text not null,
  taille      bigint,
  type        text,
  tache_id    uuid references public.taches (id) on delete set null,
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index if not exists fichiers_par_tache on public.fichiers (tache_id) where deleted_at is null;

-- Temps : la tâche qu'il concerne (facultatif)
alter table public.temps add column if not exists tache_id uuid references public.taches (id) on delete set null;

-- ---------------------------------------------------------------------
-- 2. Cohérence : tout reste dans le même espace
-- ---------------------------------------------------------------------
create or replace function public.verifier_coherence_taches()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name = 'taches_assignees' then
    if not exists (select 1 from taches_catalogue where id = new.catalogue_id and espace_id = new.espace_id)
       or not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id)
       or (new.entreprise_id is not null and not exists (
             select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id and client_id = new.client_id)) then
      raise exception 'Tâche, client ou entreprise inconnu dans cet espace';
    end if;
  elsif tg_table_name in ('taches', 'choses_a_faire') then
    if new.client_id is not null and not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id) then
      raise exception 'Client inconnu dans cet espace';
    end if;
    if new.entreprise_id is not null and not exists (
         select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id
           and (new.client_id is null or client_id = new.client_id)) then
      raise exception 'Entreprise inconnue pour ce client';
    end if;
    if tg_table_name = 'taches' then
      if new.statut_id is not null and not exists (select 1 from statuts_taches where id = new.statut_id and espace_id = new.espace_id) then
        raise exception 'Statut inconnu dans cet espace';
      end if;
      if new.catalogue_id is not null and not exists (select 1 from taches_catalogue where id = new.catalogue_id and espace_id = new.espace_id) then
        raise exception 'Tâche inconnue dans cet espace';
      end if;
      if new.temps_id is not null and not exists (select 1 from temps where id = new.temps_id and espace_id = new.espace_id) then
        raise exception 'Temps inconnu dans cet espace';
      end if;
    end if;
  elsif tg_table_name = 'fichiers' then
    if new.tache_id is not null and not exists (select 1 from taches where id = new.tache_id and espace_id = new.espace_id) then
      raise exception 'Tâche inconnue dans cet espace';
    end if;
    if split_part(new.chemin, '/', 1) <> new.espace_id::text then
      raise exception 'Chemin de fichier hors de l''espace';
    end if;
  elsif tg_table_name = 'temps' then
    if new.tache_id is not null and not exists (select 1 from taches where id = new.tache_id and espace_id = new.espace_id) then
      raise exception 'Tâche inconnue dans cet espace';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists coherence_tache on public.temps;
create trigger coherence_tache before insert or update of tache_id on public.temps
  for each row execute function public.verifier_coherence_taches();

-- Un justificatif déposé lève le statut provisoire
create or replace function public.justificatif_depose()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.tache_id is not null and new.deleted_at is null then
    update taches set provisoire = false where id = new.tache_id and provisoire;
  end if;
  return new;
end;
$$;
drop trigger if exists justificatif on public.fichiers;
create trigger justificatif after insert or update of tache_id on public.fichiers
  for each row execute function public.justificatif_depose();

do $$
declare
  t text;
begin
  foreach t in array array['taches_assignees', 'taches', 'choses_a_faire', 'fichiers'] loop
    execute format('drop trigger if exists coherence on public.%I', t);
    execute format('create trigger coherence before insert or update on public.%I for each row execute function public.verifier_coherence_taches()', t);
  end loop;
  foreach t in array array['statuts_taches', 'taches_catalogue', 'taches_assignees', 'taches', 'choses_a_faire'] loop
    execute format('drop trigger if exists maj_updated_at on public.%I', t);
    execute format('create trigger maj_updated_at before update on public.%I for each row execute function public.maj_updated_at()', t);
  end loop;
  foreach t in array array['statuts_taches', 'taches_catalogue', 'taches_assignees', 'taches', 'choses_a_faire', 'fichiers'] loop
    execute format('drop trigger if exists journal_%s on public.%I', t, t);
    execute format('create trigger journal_%s after insert or update or delete on public.%I for each row execute function public.journaliser()', t, t);
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists lecture on public.%I', t);
    execute format('create policy lecture on public.%I for select to authenticated using (public.est_membre(espace_id))', t);
    execute format('drop policy if exists ajout on public.%I', t);
    execute format('create policy ajout on public.%I for insert to authenticated with check (public.est_membre(espace_id))', t);
    execute format('drop policy if exists modif on public.%I', t);
    execute format('create policy modif on public.%I for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id))', t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 3. Stockage des fichiers : dossier = id de l'espace, privé
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public) values ('fichiers', 'fichiers', false)
  on conflict (id) do nothing;

create or replace function public.espace_du_chemin(p_chemin text)
returns uuid
language plpgsql
immutable
as $$
begin
  return split_part(p_chemin, '/', 1)::uuid;
exception when others then
  return null;
end;
$$;

drop policy if exists agrafe_fichiers_lecture on storage.objects;
create policy agrafe_fichiers_lecture on storage.objects for select to authenticated
  using (bucket_id = 'fichiers' and public.est_membre(public.espace_du_chemin(name)));
drop policy if exists agrafe_fichiers_ajout on storage.objects;
create policy agrafe_fichiers_ajout on storage.objects for insert to authenticated
  with check (bucket_id = 'fichiers' and public.est_membre(public.espace_du_chemin(name)));

-- ---------------------------------------------------------------------
-- 4. Statuts de base (une fois par espace)
-- ---------------------------------------------------------------------
create or replace function public.installer_statuts(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  perform pg_advisory_xact_lock(hashtext('statuts:' || p_espace::text));
  if exists (select 1 from statuts_taches where espace_id = p_espace) then
    return;
  end if;
  insert into statuts_taches (espace_id, nom, cle, termine, ordre) values
    (p_espace, 'À faire', 'a_faire', false, 1),
    (p_espace, 'En cours', 'en_cours', false, 2),
    (p_espace, 'En attente', 'en_attente', false, 3),
    (p_espace, 'Faite', 'faite', true, 4);
end;
$$;
revoke all on function public.installer_statuts(uuid) from public, anon;
grant execute on function public.installer_statuts(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 5. Occurrences : toujours 12 mois d'avance pour les tâches récurrentes.
-- Une occurrence annulée (corbeille) n'est jamais recréée.
-- ---------------------------------------------------------------------
create or replace function public.generer_taches(p_espace uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  a record;
  v_pas interval;
  v_date date;
  v_limite date := current_date + interval '12 months';
  v_statut uuid;
  k int;
  n int := 0;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  perform installer_statuts(p_espace);
  select id into v_statut from statuts_taches where espace_id = p_espace and cle = 'a_faire' and deleted_at is null;

  for a in
    select ta.*, c.nom, c.recurrente, c.frequence, c.intervalle, c.fin_type, c.fin_date, c.fin_nombre
      from taches_assignees ta
      join taches_catalogue c on c.id = ta.catalogue_id
     where ta.espace_id = p_espace and ta.deleted_at is null
       and c.deleted_at is null and c.archived_at is null
  loop
    if not a.recurrente then
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, a.premiere_echeance, v_statut)
      on conflict (assignation_id, echeance) where assignation_id is not null do nothing;
      continue;
    end if;
    v_pas := case a.frequence when 'jour' then interval '1 day' when 'semaine' then interval '7 days'
                              when 'mois' then interval '1 month' else interval '1 year' end;
    k := 0;
    loop
      v_date := (a.premiere_echeance + (v_pas * (k * a.intervalle)))::date;
      exit when v_date > v_limite;
      exit when a.fin_type = 'date' and a.fin_date is not null and v_date > a.fin_date;
      exit when a.fin_type = 'nombre' and a.fin_nombre is not null and k >= a.fin_nombre;
      exit when k > 1000;
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, v_date, v_statut)
      on conflict (assignation_id, echeance) where assignation_id is not null do nothing;
      if found then n := n + 1; end if;
      k := k + 1;
    end loop;
  end loop;
  return n;
end;
$$;
revoke all on function public.generer_taches(uuid) from public, anon;
grant execute on function public.generer_taches(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 6. Assigner, désassigner
-- ---------------------------------------------------------------------
create or replace function public.assigner_tache(p_catalogue uuid, p_entreprise uuid, p_premiere date)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ent entreprises%rowtype;
  v_id uuid;
begin
  select * into v_ent from entreprises where id = p_entreprise and deleted_at is null;
  if not found or not public.est_membre(v_ent.espace_id) then
    raise exception 'Entreprise introuvable';
  end if;
  insert into taches_assignees (espace_id, catalogue_id, client_id, entreprise_id, premiere_echeance)
  values (v_ent.espace_id, p_catalogue, v_ent.client_id, v_ent.id, coalesce(p_premiere, current_date))
  returning id into v_id;
  perform generer_taches(v_ent.espace_id);
  return v_id;
end;
$$;
revoke all on function public.assigner_tache(uuid, uuid, date) from public, anon;
grant execute on function public.assigner_tache(uuid, uuid, date) to authenticated;

-- Retire l'assignation : les occurrences à venir non faites partent à la corbeille,
-- les passées et les faites restent.
create or replace function public.desassigner_tache(p_assignation uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v taches_assignees%rowtype;
begin
  select * into v from taches_assignees where id = p_assignation and deleted_at is null;
  if not found or not public.est_membre(v.espace_id) then
    raise exception 'Assignation introuvable';
  end if;
  update taches_assignees set deleted_at = now() where id = p_assignation;
  update taches set deleted_at = now()
   where assignation_id = p_assignation and deleted_at is null and fait_le is null
     and (echeance is null or echeance >= current_date);
end;
$$;
revoke all on function public.desassigner_tache(uuid) from public, anon;
grant execute on function public.desassigner_tache(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 7. Changer de statut ; « Faite » enregistre la date, crée le temps
-- d'une tâche au forfait et met en provisoire s'il manque le justificatif.
-- Revenir en arrière remet la tâche ouverte et met ce temps à la corbeille.
-- ---------------------------------------------------------------------
create or replace function public.changer_statut_tache(p_tache uuid, p_statut uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v taches%rowtype;
  v_cat taches_catalogue%rowtype;
  v_termine boolean;
  v_temps uuid;
  v_client uuid;
  v_provisoire boolean := false;
begin
  select * into v from taches where id = p_tache and deleted_at is null;
  if not found or not public.est_membre(v.espace_id) then
    raise exception 'Tâche introuvable';
  end if;
  select termine into v_termine from statuts_taches where id = p_statut and espace_id = v.espace_id and deleted_at is null;
  if v_termine is null then
    raise exception 'Statut inconnu';
  end if;
  select * into v_cat from taches_catalogue where id = v.catalogue_id;

  if v_termine then
    v_provisoire := coalesce(v_cat.justificatif_obligatoire, false)
      and not exists (select 1 from fichiers where tache_id = v.id and deleted_at is null);
    v_temps := v.temps_id;
    if v_cat.comptage = 'forfait' and v_cat.duree_forfait_min is not null and v_temps is null then
      v_client := coalesce(v.client_id, (select client_id from entreprises where id = v.entreprise_id));
      insert into temps (espace_id, user_id, client_id, entreprise_id, debut, fin, note, facturable, tache_id)
      values (v.espace_id, auth.uid(), v_client, v.entreprise_id,
              now() - make_interval(mins => v_cat.duree_forfait_min), now(), v.nom, true, v.id)
      returning id into v_temps;
    end if;
    update taches set statut_id = p_statut, fait_le = coalesce(fait_le, now()), provisoire = v_provisoire,
                      demande_client = false, temps_id = v_temps
     where id = v.id;
  else
    if v.temps_id is not null and v_cat.comptage = 'forfait' then
      update temps set deleted_at = now() where id = v.temps_id and not facture;
    end if;
    update taches set statut_id = p_statut, fait_le = null, provisoire = false, demande_client = false,
                      temps_id = case when v_cat.comptage = 'forfait' then null else temps_id end
     where id = v.id;
  end if;
  return v_provisoire;
end;
$$;
revoke all on function public.changer_statut_tache(uuid, uuid) from public, anon;
grant execute on function public.changer_statut_tache(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 8. Arrêter la prestation d'un client : les tâches non gardées sont
-- annulées (récurrences arrêtées), puis le client est archivé.
-- p_garder : assignations et tâches à garder
-- ---------------------------------------------------------------------
create or replace function public.arreter_prestation(p_client uuid, p_garder uuid[])
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_espace uuid;
  a record;
begin
  select espace_id into v_espace from clients where id = p_client and deleted_at is null;
  if v_espace is null or not public.est_membre(v_espace) then
    raise exception 'Client introuvable';
  end if;
  for a in select id from taches_assignees where client_id = p_client and deleted_at is null
                and not (id = any(coalesce(p_garder, '{}'))) loop
    perform desassigner_tache(a.id);
  end loop;
  update taches set deleted_at = now()
   where client_id = p_client and deleted_at is null and fait_le is null
     and not (id = any(coalesce(p_garder, '{}')))
     and (assignation_id is null or not (assignation_id = any(coalesce(p_garder, '{}'))));
  update clients set archived_at = now() where id = p_client;
end;
$$;
revoke all on function public.arreter_prestation(uuid, uuid[]) from public, anon;
grant execute on function public.arreter_prestation(uuid, uuid[]) to authenticated;
