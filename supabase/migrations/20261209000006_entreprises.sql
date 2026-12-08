-- Agrafe : les entreprises d'un client (ex. une SARL et une SCEA), créées comme les projets.
-- Un temps peut préciser l'entreprise concernée.

create table public.entreprises (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  client_id   uuid not null references public.clients (id) on delete cascade,
  nom         text not null check (length(trim(nom)) > 0),
  siret       text,
  adresse     text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  archived_at timestamptz,
  deleted_at  timestamptz
);
create index entreprises_par_client on public.entreprises (client_id) where deleted_at is null;

create trigger coherence before insert or update on public.entreprises
  for each row execute function public.verifier_coherence_projet();
create trigger maj_updated_at before update on public.entreprises
  for each row execute function public.maj_updated_at();
create trigger journal_entreprises after insert or update or delete on public.entreprises
  for each row execute function public.journaliser();

alter table public.entreprises enable row level security;
create policy lecture on public.entreprises for select to authenticated using (public.est_membre(espace_id));
create policy ajout   on public.entreprises for insert to authenticated with check (public.est_membre(espace_id));
create policy modif   on public.entreprises for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.entreprises to authenticated;
revoke all on public.entreprises from anon;

-- Reprise : le champ texte « Entreprise » des fiches devient une première entreprise
insert into public.entreprises (espace_id, client_id, nom, adresse)
select espace_id, id, trim(entreprise), adresse
from public.clients
where entreprise is not null and length(trim(entreprise)) > 0 and deleted_at is null;

-- Temps : entreprise facultative, qui doit appartenir au client du temps
alter table public.temps add column if not exists entreprise_id uuid references public.entreprises (id);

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
  if new.entreprise_id is not null and not exists (
    select 1 from public.entreprises
    where id = new.entreprise_id and espace_id = new.espace_id
      and (new.client_id is null or client_id = new.client_id)
  ) then
    raise exception 'Entreprise inconnue pour ce client';
  end if;
  return new;
end;
$$;
