-- =====================================================================
-- Agrafe : migration 51
-- Sous-entrepôts d'une entreprise (encart Douanes) : n° d'accise du lieu et adresse,
-- rangés sous le n° d'accise principal. Corbeille (deleted_at) et journal.
-- Structure seule, rejouable.
-- =====================================================================

create table if not exists public.entrepots (
  id            uuid primary key default gen_random_uuid(),
  espace_id     uuid not null references public.espaces (id) on delete cascade,
  entreprise_id uuid not null references public.entreprises (id) on delete cascade,
  accise        text,
  adresse       text,
  ordre         integer not null default 0,
  created_by    uuid default auth.uid(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists entrepots_par_entreprise on public.entrepots (entreprise_id) where deleted_at is null;

-- Cohérence : l'entreprise est dans le même espace
create or replace function public.verifier_coherence_entrepot()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id) then
    raise exception 'Entreprise inconnue dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence on public.entrepots;
create trigger coherence before insert or update on public.entrepots
  for each row execute function public.verifier_coherence_entrepot();

drop trigger if exists maj_updated_at on public.entrepots;
create trigger maj_updated_at before update on public.entrepots for each row execute function public.maj_updated_at();
drop trigger if exists journal_entrepots on public.entrepots;
create trigger journal_entrepots after insert or update or delete on public.entrepots for each row execute function public.journaliser();

alter table public.entrepots enable row level security;
drop policy if exists lecture on public.entrepots;
create policy lecture on public.entrepots for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.entrepots;
create policy ajout on public.entrepots for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.entrepots;
create policy modif on public.entrepots for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.entrepots to authenticated;
