-- =====================================================================
-- Agrafe : migration 34
-- Trames des déclarations (formulaires PDF à remplir) tenues dans
-- Référentiel > Trames, et tâches génériques Conditionnement et
-- Transaction vrac à côté de la Revendication, et déclarations de repli,
-- déclassement, renonciation et changement de dénomination.
-- À passer après la 33. Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.taches_catalogue drop constraint if exists taches_catalogue_special_check;
alter table public.taches_catalogue add constraint taches_catalogue_special_check
  check (special is null or special in ('revendication', 'conditionnement', 'transaction_vrac', 'repli', 'declassement', 'renonciation', 'changement_denomination'));

create table if not exists public.trames (
  id           uuid primary key default gen_random_uuid(),
  espace_id    uuid not null references public.espaces (id) on delete cascade,
  nom          text not null check (length(trim(nom)) > 0),
  declaration  text check (declaration is null or declaration in ('revendication', 'conditionnement', 'transaction_vrac', 'repli', 'declassement', 'renonciation', 'changement_denomination')),
  fichier_id   uuid references public.fichiers (id) on delete set null,
  -- correspondance des zones du formulaire : [{ "champ": nom de la zone, "info": information, "ligne": n° de ligne }]
  champs       jsonb not null default '[]'::jsonb check (jsonb_typeof(champs) = 'array'),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz
);
create index if not exists trames_par_espace on public.trames (espace_id) where deleted_at is null;

create or replace function public.verifier_trame()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.fichier_id is not null and not exists (select 1 from fichiers where id = new.fichier_id and espace_id = new.espace_id) then
    raise exception 'Fichier inconnu dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence on public.trames;
create trigger coherence before insert or update on public.trames
  for each row execute function public.verifier_trame();
drop trigger if exists maj_updated_at on public.trames;
create trigger maj_updated_at before update on public.trames
  for each row execute function public.maj_updated_at();
drop trigger if exists journal_trames on public.trames;
create trigger journal_trames after insert or update or delete on public.trames
  for each row execute function public.journaliser();

alter table public.trames enable row level security;
drop policy if exists lecture on public.trames;
create policy lecture on public.trames for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.trames;
create policy ajout on public.trames for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.trames;
create policy modif on public.trames for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.trames to authenticated;
