-- =====================================================================
-- Agrafe : migration 32
-- Labels des cuvées (HVE, Vegan…) : liste propre à chaque prestataire,
-- tenue dans Référentiel > Labels. Une cuvée peut en porter plusieurs.
-- Bio reste une case à part.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.labels (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  nom         text not null check (length(trim(nom)) > 0),
  ordre       integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index if not exists labels_par_espace on public.labels (espace_id) where deleted_at is null;

alter table public.cuvees add column if not exists labels uuid[] not null default '{}';

drop trigger if exists maj_updated_at on public.labels;
create trigger maj_updated_at before update on public.labels
  for each row execute function public.maj_updated_at();
drop trigger if exists journal_labels on public.labels;
create trigger journal_labels after insert or update or delete on public.labels
  for each row execute function public.journaliser();

-- Une cuvée ne porte que des labels de son espace
create or replace function public.verifier_labels_cuvee()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if exists (select 1 from unnest(new.labels) l where not exists (select 1 from labels where id = l and espace_id = new.espace_id)) then
    raise exception 'Label inconnu dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence_labels on public.cuvees;
create trigger coherence_labels before insert or update of labels on public.cuvees
  for each row execute function public.verifier_labels_cuvee();

alter table public.labels enable row level security;
drop policy if exists lecture on public.labels;
create policy lecture on public.labels for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.labels;
create policy ajout on public.labels for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.labels;
create policy modif on public.labels for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.labels to authenticated;
