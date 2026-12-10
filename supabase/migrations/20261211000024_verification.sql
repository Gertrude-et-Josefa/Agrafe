-- =====================================================================
-- Agrafe : migration 24
-- Vérification : une tâche du catalogue peut porter des points de contrôle,
-- qui apparaissent en cases à cocher sur chacune de ses tâches.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.taches_catalogue add column if not exists verification boolean not null default false;

create table if not exists public.points_controle (
  id            uuid primary key default gen_random_uuid(),
  espace_id     uuid not null references public.espaces (id) on delete cascade,
  catalogue_id  uuid not null references public.taches_catalogue (id) on delete cascade,
  libelle       text not null check (length(trim(libelle)) > 0),
  ordre         integer not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz
);
create index if not exists points_par_catalogue on public.points_controle (catalogue_id) where deleted_at is null;

create table if not exists public.controles_taches (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  tache_id    uuid not null references public.taches (id) on delete cascade,
  point_id    uuid not null references public.points_controle (id) on delete cascade,
  coche       boolean not null default true,
  coche_par   uuid default auth.uid(),
  coche_le    timestamptz not null default now(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (tache_id, point_id)
);
create index if not exists controles_par_espace on public.controles_taches (espace_id);

create or replace function public.verifier_coherence_point()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from taches_catalogue where id = new.catalogue_id and espace_id = new.espace_id) then
    raise exception 'Tâche du catalogue inconnue dans cet espace';
  end if;
  return new;
end;
$$;

create or replace function public.verifier_coherence_controle()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cat uuid;
begin
  select catalogue_id into v_cat from taches where id = new.tache_id and espace_id = new.espace_id;
  if not found then
    raise exception 'Tâche inconnue dans cet espace';
  end if;
  if not exists (select 1 from points_controle where id = new.point_id and espace_id = new.espace_id and catalogue_id is not distinct from v_cat) then
    raise exception 'Point de contrôle étranger à cette tâche';
  end if;
  new.coche_le := now();
  new.coche_par := auth.uid();
  return new;
end;
$$;

drop trigger if exists coherence on public.points_controle;
create trigger coherence before insert or update on public.points_controle
  for each row execute function public.verifier_coherence_point();
drop trigger if exists coherence on public.controles_taches;
create trigger coherence before insert or update on public.controles_taches
  for each row execute function public.verifier_coherence_controle();

drop trigger if exists maj_updated_at on public.points_controle;
create trigger maj_updated_at before update on public.points_controle
  for each row execute function public.maj_updated_at();
drop trigger if exists maj_updated_at on public.controles_taches;
create trigger maj_updated_at before update on public.controles_taches
  for each row execute function public.maj_updated_at();

drop trigger if exists journal_points_controle on public.points_controle;
create trigger journal_points_controle after insert or update or delete on public.points_controle
  for each row execute function public.journaliser();
drop trigger if exists journal_controles_taches on public.controles_taches;
create trigger journal_controles_taches after insert or update or delete on public.controles_taches
  for each row execute function public.journaliser();

alter table public.points_controle enable row level security;
drop policy if exists lecture on public.points_controle;
create policy lecture on public.points_controle for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.points_controle;
create policy ajout on public.points_controle for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.points_controle;
create policy modif on public.points_controle for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.points_controle to authenticated;

alter table public.controles_taches enable row level security;
drop policy if exists lecture on public.controles_taches;
create policy lecture on public.controles_taches for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.controles_taches;
create policy ajout on public.controles_taches for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.controles_taches;
create policy modif on public.controles_taches for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.controles_taches to authenticated;
