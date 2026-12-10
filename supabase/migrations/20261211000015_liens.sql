-- =====================================================================
-- Agrafe : migration 15, liens vers des fichiers ou dossiers externes
-- (Drive, Excel en ligne…), joints à une note, un message ou une tâche.
-- Seuls le nom et l'adresse sont gardés : Agrafe n'ouvre pas le fichier.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.liens (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  nom         text not null check (length(trim(nom)) > 0),
  url         text not null check (url ~* '^https?://'),
  source      text not null default 'lien' check (source in ('lien', 'drive')),
  dossier     boolean not null default false,
  suivi_id    uuid references public.suivi (id) on delete set null,
  tache_id    uuid references public.taches (id) on delete set null,
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index if not exists liens_par_suivi on public.liens (suivi_id) where deleted_at is null;
create index if not exists liens_par_tache on public.liens (tache_id) where deleted_at is null;

create or replace function public.verifier_coherence_liens()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.suivi_id is not null and not exists (select 1 from suivi where id = new.suivi_id and espace_id = new.espace_id) then
    raise exception 'Note inconnue dans cet espace';
  end if;
  if new.tache_id is not null and not exists (select 1 from taches where id = new.tache_id and espace_id = new.espace_id) then
    raise exception 'Tâche inconnue dans cet espace';
  end if;
  return new;
end;
$$;

drop trigger if exists coherence on public.liens;
create trigger coherence before insert or update on public.liens
  for each row execute function public.verifier_coherence_liens();
drop trigger if exists maj_updated_at on public.liens;
create trigger maj_updated_at before update on public.liens
  for each row execute function public.maj_updated_at();
drop trigger if exists journal_liens on public.liens;
create trigger journal_liens after insert or update or delete on public.liens
  for each row execute function public.journaliser();

alter table public.liens enable row level security;
drop policy if exists lecture on public.liens;
create policy lecture on public.liens for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.liens;
create policy ajout on public.liens for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.liens;
create policy modif on public.liens for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.liens to authenticated;
