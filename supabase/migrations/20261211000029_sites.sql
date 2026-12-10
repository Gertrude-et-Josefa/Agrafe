-- =====================================================================
-- Agrafe : migration 29
-- Sites du prestataire (douane, interprofession…) : saisis une fois, avec
-- le lien et les tâches du catalogue concernées. Dans la fiche client, on
-- ne renseigne plus que l'identifiant pour chaque site.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.sites (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  type        text not null check (length(trim(type)) > 0),
  url         text not null check (url ~* '^https?://'),
  catalogues  uuid[] not null default '{}',
  ordre       integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index if not exists sites_par_espace on public.sites (espace_id) where deleted_at is null;

-- Un accès client peut maintenant pointer vers un site : le type et le lien viennent alors du site
alter table public.acces_clients add column if not exists site_id uuid references public.sites (id) on delete cascade;
alter table public.acces_clients alter column type drop not null;
alter table public.acces_clients alter column url drop not null;
alter table public.acces_clients drop constraint if exists acces_site_ou_lien;
alter table public.acces_clients add constraint acces_site_ou_lien check (site_id is not null or (type is not null and url is not null));

create or replace function public.verifier_coherence_sites()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from unnest(new.catalogues) c where not exists (select 1 from taches_catalogue where id = c and espace_id = new.espace_id)) then
    raise exception 'Tâche du catalogue inconnue dans cet espace';
  end if;
  return new;
end;
$$;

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
  if new.site_id is not null and not exists (select 1 from sites where id = new.site_id and espace_id = new.espace_id) then
    raise exception 'Site inconnu dans cet espace';
  end if;
  if exists (select 1 from unnest(new.catalogues) c where not exists (select 1 from taches_catalogue where id = c and espace_id = new.espace_id)) then
    raise exception 'Tâche du catalogue inconnue dans cet espace';
  end if;
  return new;
end;
$$;

drop trigger if exists coherence on public.sites;
create trigger coherence before insert or update on public.sites
  for each row execute function public.verifier_coherence_sites();
drop trigger if exists maj_updated_at on public.sites;
create trigger maj_updated_at before update on public.sites
  for each row execute function public.maj_updated_at();
drop trigger if exists journal_sites on public.sites;
create trigger journal_sites after insert or update or delete on public.sites
  for each row execute function public.journaliser();

alter table public.sites enable row level security;
drop policy if exists lecture on public.sites;
create policy lecture on public.sites for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.sites;
create policy ajout on public.sites for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.sites;
create policy modif on public.sites for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.sites to authenticated;
