-- =====================================================================
-- Agrafe : migration 2, gestion des temps (version express)
-- Clients, projets, étiquettes réutilisables, temps et chrono.
-- Tout appartient à un espace prestataire ; seuls ses membres y accèdent.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Réglages de l'espace (arrondi, taux)
-- ---------------------------------------------------------------------
create table public.reglages_temps (
  espace_id        uuid primary key references public.espaces (id) on delete cascade,
  arrondi_minutes  integer not null default 15 check (arrondi_minutes in (1, 5, 10, 15, 30, 60)),
  taux_horaire     numeric(10, 2),
  objectif_jour_minutes integer not null default 180 check (objectif_jour_minutes between 0 and 1440), -- objectif facturable par jour
  updated_at       timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Clients (version express ; les fiches complètes viendront à l'étape 2)
-- ---------------------------------------------------------------------
create table public.clients (
  id                 uuid primary key default gen_random_uuid(),
  espace_id          uuid not null references public.espaces (id) on delete cascade,
  nom                text not null check (length(trim(nom)) > 0),
  entreprise         text,
  adresse            text,
  distance_ar_km     numeric(7, 1) check (distance_ar_km is null or distance_ar_km >= 0),
  taux_horaire       numeric(10, 2),
  note               text,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  deleted_at         timestamptz
);
create index clients_par_espace on public.clients (espace_id) where deleted_at is null;

-- ---------------------------------------------------------------------
-- Projets (les #projets), rattachés à un client
-- ---------------------------------------------------------------------
create table public.projets (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  client_id   uuid not null references public.clients (id) on delete cascade,
  nom         text not null check (length(trim(nom)) > 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index projets_par_client on public.projets (client_id) where deleted_at is null;

-- ---------------------------------------------------------------------
-- Étiquettes réutilisables (ex. « sur place ») ; compte_deplacement
-- indique qu'elle vaut un déplacement (kilomètres comptés dans le rapport)
-- ---------------------------------------------------------------------
create table public.etiquettes (
  id                  uuid primary key default gen_random_uuid(),
  espace_id           uuid not null references public.espaces (id) on delete cascade,
  nom                 text not null check (length(trim(nom)) > 0),
  compte_deplacement  boolean not null default false,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  deleted_at          timestamptz
);
create unique index etiquettes_nom_unique on public.etiquettes (espace_id, lower(nom)) where deleted_at is null;

-- ---------------------------------------------------------------------
-- Temps : fin vide = chrono en cours
-- Statuts : facturable -> facturé -> payé
-- ---------------------------------------------------------------------
create table public.temps (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  user_id     uuid not null default auth.uid() references auth.users (id),
  client_id   uuid references public.clients (id),
  projet_id   uuid references public.projets (id),
  debut       timestamptz not null default now(),
  fin         timestamptz,
  note        text,
  facturable  boolean not null default true,
  facture     boolean not null default false,
  paye        boolean not null default false,
  derniere_confirmation timestamptz not null default now(),  -- rappel « le chrono tourne encore ? »
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  constraint fin_apres_debut check (fin is null or fin >= debut),
  constraint facture_si_facturable check (not facture or facturable),
  constraint paye_si_facture check (not paye or facture)
);
create index temps_par_espace on public.temps (espace_id, debut desc) where deleted_at is null;
-- Un seul chrono en cours par utilisateur
create unique index un_chrono_par_utilisateur on public.temps (user_id) where fin is null and deleted_at is null;

create table public.temps_etiquettes (
  temps_id      uuid not null references public.temps (id) on delete cascade,
  etiquette_id  uuid not null references public.etiquettes (id) on delete cascade,
  espace_id     uuid not null references public.espaces (id) on delete cascade,
  primary key (temps_id, etiquette_id)
);

-- ---------------------------------------------------------------------
-- Cohérence : le projet appartient bien au client, et tout reste
-- dans le même espace (empêche de rattacher la donnée d'un autre espace)
-- ---------------------------------------------------------------------
create or replace function public.verifier_coherence_temps()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.client_id is not null and not exists (
    select 1 from public.clients where id = new.client_id and espace_id = new.espace_id
  ) then
    raise exception 'Client inconnu dans cet espace';
  end if;
  if new.projet_id is not null and not exists (
    select 1 from public.projets
    where id = new.projet_id and espace_id = new.espace_id
      and (new.client_id is null or client_id = new.client_id)
  ) then
    raise exception 'Projet inconnu pour ce client';
  end if;
  return new;
end;
$$;

create trigger coherence before insert or update on public.temps
  for each row execute function public.verifier_coherence_temps();

create or replace function public.verifier_coherence_projet()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.clients where id = new.client_id and espace_id = new.espace_id) then
    raise exception 'Client inconnu dans cet espace';
  end if;
  return new;
end;
$$;

create trigger coherence before insert or update on public.projets
  for each row execute function public.verifier_coherence_projet();

create or replace function public.verifier_coherence_etiquette()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.temps where id = new.temps_id and espace_id = new.espace_id)
     or not exists (select 1 from public.etiquettes where id = new.etiquette_id and espace_id = new.espace_id) then
    raise exception 'Étiquette ou temps inconnu dans cet espace';
  end if;
  return new;
end;
$$;

create trigger coherence before insert or update on public.temps_etiquettes
  for each row execute function public.verifier_coherence_etiquette();

-- ---------------------------------------------------------------------
-- Démarrer un chrono : arrête celui en cours (s'il existe) puis en lance un
-- ---------------------------------------------------------------------
create or replace function public.demarrer_chrono(
  p_espace uuid,
  p_client uuid default null,
  p_projet uuid default null,
  p_note text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_id uuid;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;

  update public.temps
     set fin = now()
   where user_id = auth.uid() and fin is null and deleted_at is null;

  insert into public.temps (espace_id, client_id, projet_id, note)
  values (p_espace, p_client, p_projet, p_note)
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.demarrer_chrono(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.demarrer_chrono(uuid, uuid, uuid, text) to authenticated;

-- ---------------------------------------------------------------------
-- Horodatage, journal
-- ---------------------------------------------------------------------
create trigger maj_updated_at before update on public.reglages_temps for each row execute function public.maj_updated_at();
create trigger maj_updated_at before update on public.clients        for each row execute function public.maj_updated_at();
create trigger maj_updated_at before update on public.projets        for each row execute function public.maj_updated_at();
create trigger maj_updated_at before update on public.etiquettes     for each row execute function public.maj_updated_at();
create trigger maj_updated_at before update on public.temps          for each row execute function public.maj_updated_at();

create trigger journal_clients    after insert or update or delete on public.clients    for each row execute function public.journaliser();
create trigger journal_projets    after insert or update or delete on public.projets    for each row execute function public.journaliser();
create trigger journal_etiquettes after insert or update or delete on public.etiquettes for each row execute function public.journaliser();
create trigger journal_temps      after insert or update or delete on public.temps      for each row execute function public.journaliser();

-- ---------------------------------------------------------------------
-- Règles d'accès : membres de l'espace uniquement.
-- Pas d'effacement définitif : on renseigne deleted_at (corbeille).
-- ---------------------------------------------------------------------
alter table public.reglages_temps   enable row level security;
alter table public.clients          enable row level security;
alter table public.projets          enable row level security;
alter table public.etiquettes       enable row level security;
alter table public.temps            enable row level security;
alter table public.temps_etiquettes enable row level security;

create policy lecture on public.reglages_temps for select to authenticated using (public.est_membre(espace_id));
create policy ajout   on public.reglages_temps for insert to authenticated with check (public.est_admin(espace_id));
create policy modif   on public.reglages_temps for update to authenticated using (public.est_admin(espace_id)) with check (public.est_admin(espace_id));

create policy lecture on public.clients for select to authenticated using (public.est_membre(espace_id));
create policy ajout   on public.clients for insert to authenticated with check (public.est_membre(espace_id));
create policy modif   on public.clients for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));

create policy lecture on public.projets for select to authenticated using (public.est_membre(espace_id));
create policy ajout   on public.projets for insert to authenticated with check (public.est_membre(espace_id));
create policy modif   on public.projets for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));

create policy lecture on public.etiquettes for select to authenticated using (public.est_membre(espace_id));
create policy ajout   on public.etiquettes for insert to authenticated with check (public.est_membre(espace_id));
create policy modif   on public.etiquettes for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));

create policy lecture on public.temps for select to authenticated using (public.est_membre(espace_id));
create policy ajout   on public.temps for insert to authenticated with check (public.est_membre(espace_id) and user_id = auth.uid());
create policy modif   on public.temps for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));

-- Les étiquettes d'un temps se cochent et se décochent (lien sans valeur propre)
create policy lecture on public.temps_etiquettes for select to authenticated using (public.est_membre(espace_id));
create policy ajout   on public.temps_etiquettes for insert to authenticated with check (public.est_membre(espace_id));
create policy retrait on public.temps_etiquettes for delete to authenticated using (public.est_membre(espace_id));

grant select, insert, update on public.reglages_temps, public.clients, public.projets, public.etiquettes, public.temps to authenticated;
grant select, insert, delete on public.temps_etiquettes to authenticated;
revoke all on public.reglages_temps, public.clients, public.projets, public.etiquettes, public.temps, public.temps_etiquettes from anon;
