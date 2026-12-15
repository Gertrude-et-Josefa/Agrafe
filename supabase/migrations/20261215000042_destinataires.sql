-- DAE : TVA des organismes (transporteurs…) et annuaire des destinataires (clients des clients),
-- commun à l'espace et rattaché à une ou plusieurs entreprises. Structure seule. Rejouable.

alter table public.organismes add column if not exists tva text;

create table if not exists public.destinataires (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  nom         text not null check (length(trim(nom)) > 0),
  adresse     text,
  pays        text,
  tva         text,
  accise      text,
  entrepot    text,
  statut      text,
  note        text,
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  archived_at timestamptz,
  deleted_at  timestamptz
);
create index if not exists destinataires_par_espace on public.destinataires (espace_id) where deleted_at is null;

create table if not exists public.destinataires_entreprises (
  id              uuid primary key default gen_random_uuid(),
  espace_id       uuid not null references public.espaces (id) on delete cascade,
  destinataire_id uuid not null references public.destinataires (id) on delete cascade,
  entreprise_id   uuid not null references public.entreprises (id) on delete cascade,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz
);
create unique index if not exists destinataires_entreprises_unique
  on public.destinataires_entreprises (destinataire_id, entreprise_id) where deleted_at is null;
create index if not exists destinataires_par_entreprise on public.destinataires_entreprises (entreprise_id) where deleted_at is null;

-- Cohérence : destinataire et entreprise du même espace
create or replace function public.verifier_coherence_destinataires()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from destinataires where id = new.destinataire_id and espace_id = new.espace_id) then
    raise exception 'Destinataire inconnu dans cet espace';
  end if;
  if not exists (select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id) then
    raise exception 'Entreprise inconnue dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence on public.destinataires_entreprises;
create trigger coherence before insert or update on public.destinataires_entreprises
  for each row execute function public.verifier_coherence_destinataires();

do $$
declare
  t text;
begin
  foreach t in array array['destinataires', 'destinataires_entreprises'] loop
    execute format('drop trigger if exists maj_updated_at on public.%I', t);
    execute format('create trigger maj_updated_at before update on public.%I for each row execute function public.maj_updated_at()', t);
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
  end loop;
end;
$$;
