-- =====================================================================
-- Agrafe : migration 33
-- Produits de l'entreprise (un code produit douane pour un millésime),
-- avec les volumes gardés en cave particulière,
-- saisis ou chargés depuis la déclaration de récolte, et cuvées rangées
-- sous leur produit avec leur contenance.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.produits (
  id               uuid primary key default gen_random_uuid(),
  espace_id        uuid not null references public.espaces (id) on delete cascade,
  client_id        uuid references public.clients (id) on delete cascade,
  entreprise_id    uuid not null references public.entreprises (id) on delete cascade,
  millesime        integer not null check (millesime between 1900 and 2200),
  code_produit     text not null check (length(trim(code_produit)) > 0),
  nom              text,
  appellation_id   uuid references public.bases_lignes (id) on delete set null,
  mention          text,
  -- volumes gardés en cave particulière (lignes K, L et P de la déclaration)
  cave_particuliere_hl  numeric(12, 2),
  vinification_hl       numeric(12, 2),
  revendicable_hl       numeric(12, 2),
  source           text not null default 'saisie' check (source in ('saisie', 'declaration')),
  declaration      text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);
create index if not exists produits_par_entreprise on public.produits (entreprise_id) where deleted_at is null;
create unique index if not exists produits_un_par_code on public.produits (entreprise_id, millesime, code_produit) where deleted_at is null;

alter table public.cuvees add column if not exists produit_id uuid references public.produits (id) on delete set null;
alter table public.cuvees add column if not exists contenance_cl numeric(10, 2) check (contenance_cl is null or contenance_cl > 0);

-- Cohérence : entreprise, appellation et produit de l'espace
create or replace function public.verifier_produit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name = 'produits' then
    if not exists (select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id
                     and (new.client_id is null or client_id = new.client_id)) then
      raise exception 'Entreprise inconnue dans cet espace';
    end if;
    if new.appellation_id is not null and not exists (select 1 from bases_lignes where id = new.appellation_id and espace_id = new.espace_id) then
      raise exception 'Appellation inconnue dans cet espace';
    end if;
  elsif new.produit_id is not null
        and not exists (select 1 from produits where id = new.produit_id and entreprise_id = new.entreprise_id) then
    raise exception 'Produit inconnu pour cette entreprise';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence on public.produits;
create trigger coherence before insert or update on public.produits
  for each row execute function public.verifier_produit();
drop trigger if exists coherence_produit on public.cuvees;
create trigger coherence_produit before insert or update of produit_id, entreprise_id on public.cuvees
  for each row execute function public.verifier_produit();

drop trigger if exists maj_updated_at on public.produits;
create trigger maj_updated_at before update on public.produits
  for each row execute function public.maj_updated_at();
drop trigger if exists journal_produits on public.produits;
create trigger journal_produits after insert or update or delete on public.produits
  for each row execute function public.journaliser();

alter table public.produits enable row level security;
drop policy if exists lecture on public.produits;
create policy lecture on public.produits for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.produits;
create policy ajout on public.produits for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.produits;
create policy modif on public.produits for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.produits to authenticated;
