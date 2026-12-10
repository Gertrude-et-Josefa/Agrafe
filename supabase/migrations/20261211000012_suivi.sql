-- =====================================================================
-- Agrafe : migration 12, module Suivi
-- Notes privées et messages au client, par entreprise ; liens vers une
-- tâche (« / ») ou une chose à faire (« // ») ; pièces jointes ; lecture
-- depuis l'Accueil. Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.suivi (
  id             uuid primary key default gen_random_uuid(),
  espace_id      uuid not null references public.espaces (id) on delete cascade,
  client_id      uuid references public.clients (id) on delete cascade,
  entreprise_id  uuid references public.entreprises (id) on delete cascade,
  type           text not null default 'note' check (type in ('note', 'message')),
  cote           text not null default 'prestataire' check (cote in ('prestataire', 'client')),
  texte          text not null default '',
  date_suivi     date not null default current_date,
  tache_id       uuid references public.taches (id) on delete set null,
  chose_id       uuid references public.choses_a_faire (id) on delete set null,
  coche          boolean not null default false,
  whatsapp       boolean not null default false,
  lu_le          timestamptz,
  created_by     uuid default auth.uid(),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  deleted_at     timestamptz
);
create index if not exists suivi_par_entreprise on public.suivi (entreprise_id, date_suivi desc) where deleted_at is null;
create index if not exists suivi_non_lus on public.suivi (espace_id) where deleted_at is null and lu_le is null;
create index if not exists suivi_par_tache on public.suivi (tache_id) where deleted_at is null;

-- Pièces jointes des notes et messages
alter table public.fichiers add column if not exists suivi_id uuid references public.suivi (id) on delete set null;
create index if not exists fichiers_par_suivi on public.fichiers (suivi_id) where deleted_at is null;

-- ---------------------------------------------------------------------
-- Cohérence : tout reste dans le même espace
-- ---------------------------------------------------------------------
create or replace function public.verifier_coherence_suivi()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name = 'suivi' then
    if new.client_id is not null and not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id) then
      raise exception 'Client inconnu dans cet espace';
    end if;
    if new.entreprise_id is not null and not exists (
         select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id
           and (new.client_id is null or client_id = new.client_id)) then
      raise exception 'Entreprise inconnue pour ce client';
    end if;
    if new.tache_id is not null and not exists (select 1 from taches where id = new.tache_id and espace_id = new.espace_id) then
      raise exception 'Tâche inconnue dans cet espace';
    end if;
    if new.chose_id is not null and not exists (select 1 from choses_a_faire where id = new.chose_id and espace_id = new.espace_id) then
      raise exception 'Chose à faire inconnue dans cet espace';
    end if;
  elsif tg_table_name = 'fichiers' then
    if new.suivi_id is not null and not exists (select 1 from suivi where id = new.suivi_id and espace_id = new.espace_id) then
      raise exception 'Note inconnue dans cet espace';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists coherence on public.suivi;
create trigger coherence before insert or update on public.suivi
  for each row execute function public.verifier_coherence_suivi();
drop trigger if exists coherence_suivi on public.fichiers;
create trigger coherence_suivi before insert or update of suivi_id on public.fichiers
  for each row execute function public.verifier_coherence_suivi();

drop trigger if exists maj_updated_at on public.suivi;
create trigger maj_updated_at before update on public.suivi
  for each row execute function public.maj_updated_at();
drop trigger if exists journal_suivi on public.suivi;
create trigger journal_suivi after insert or update or delete on public.suivi
  for each row execute function public.journaliser();

alter table public.suivi enable row level security;
drop policy if exists lecture on public.suivi;
create policy lecture on public.suivi for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.suivi;
create policy ajout on public.suivi for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.suivi;
create policy modif on public.suivi for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.suivi to authenticated;

-- Une chose à faire cochée ou décochée met à jour la note qui l'a créée
create or replace function public.suivi_chose_cochee()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (new.fait_le is null) is distinct from (old.fait_le is null) then
    update suivi set coche = new.fait_le is not null where chose_id = new.id and coche is distinct from (new.fait_le is not null);
  end if;
  return new;
end;
$$;
drop trigger if exists suivi_chose on public.choses_a_faire;
create trigger suivi_chose after update of fait_le on public.choses_a_faire
  for each row execute function public.suivi_chose_cochee();

-- ---------------------------------------------------------------------
-- Noms des membres de l'espace (auteurs des notes)
-- ---------------------------------------------------------------------
create or replace function public.membres_de(p_espace uuid)
returns table (user_id uuid, nom text, email text)
language sql
stable
security definer
set search_path = public
as $$
  select m.user_id, coalesce(nullif(trim(p.nom), ''), p.email), p.email
  from membres m join profils p on p.id = m.user_id
  where m.espace_id = p_espace and public.est_membre(p_espace);
$$;
grant execute on function public.membres_de(uuid) to authenticated;
