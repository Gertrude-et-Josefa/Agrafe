-- =====================================================================
-- Agrafe : migration 28
-- Accès d'un client : les sites où l'on réalise ses tâches (douane,
-- interprofession…), avec l'identifiant à coller. Jamais de mot de passe.
-- Chaque accès peut être affecté à des tâches du catalogue : il apparaît
-- alors sur ces tâches, avec un bouton qui copie l'identifiant et ouvre le site.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.acces_clients (
  id            uuid primary key default gen_random_uuid(),
  espace_id     uuid not null references public.espaces (id) on delete cascade,
  client_id     uuid not null references public.clients (id) on delete cascade,
  entreprise_id uuid references public.entreprises (id) on delete set null,
  type          text not null check (length(trim(type)) > 0),
  url           text not null check (url ~* '^https?://'),
  identifiant   text,
  catalogues    uuid[] not null default '{}',
  ordre         integer not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists acces_par_client on public.acces_clients (client_id) where deleted_at is null;

create or replace function public.verifier_coherence_acces()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id) then
    raise exception 'Client inconnu dans cet espace';
  end if;
  if new.entreprise_id is not null and not exists (select 1 from entreprises where id = new.entreprise_id and client_id = new.client_id) then
    raise exception 'Entreprise étrangère à ce client';
  end if;
  if exists (select 1 from unnest(new.catalogues) c where not exists (select 1 from taches_catalogue where id = c and espace_id = new.espace_id)) then
    raise exception 'Tâche du catalogue inconnue dans cet espace';
  end if;
  return new;
end;
$$;

drop trigger if exists coherence on public.acces_clients;
create trigger coherence before insert or update on public.acces_clients
  for each row execute function public.verifier_coherence_acces();
drop trigger if exists maj_updated_at on public.acces_clients;
create trigger maj_updated_at before update on public.acces_clients
  for each row execute function public.maj_updated_at();
drop trigger if exists journal_acces_clients on public.acces_clients;
create trigger journal_acces_clients after insert or update or delete on public.acces_clients
  for each row execute function public.journaliser();

alter table public.acces_clients enable row level security;
drop policy if exists lecture on public.acces_clients;
create policy lecture on public.acces_clients for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.acces_clients;
create policy ajout on public.acces_clients for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.acces_clients;
create policy modif on public.acces_clients for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.acces_clients to authenticated;
