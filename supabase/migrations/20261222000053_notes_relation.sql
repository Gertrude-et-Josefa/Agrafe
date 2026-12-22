-- =====================================================================
-- Agrafe : migration 53
-- Onglet « Relations » de la fiche client : notes de relation (texte au format
-- Markdown, déposées ou importées depuis un fichier .md). Chaque dépôt laisse
-- une ligne dans le Suivi de chaque entreprise du client, reliée à la note.
-- La note existante du client (clients.note) devient une première note.
-- Corbeille (deleted_at) et journal. Rejouable, uniquement des ajouts.
-- =====================================================================

create table if not exists public.notes_relation (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  client_id   uuid not null references public.clients (id) on delete cascade,
  titre       text not null default '',
  contenu     text not null default '',
  fichier_nom text,
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index if not exists notes_relation_par_client on public.notes_relation (client_id, created_at desc) where deleted_at is null;

-- Lien Suivi → note de relation
alter table public.suivi add column if not exists relation_id uuid references public.notes_relation (id) on delete set null;
create index if not exists suivi_par_relation on public.suivi (relation_id) where deleted_at is null;

-- Cohérence : le client est dans le même espace
create or replace function public.verifier_coherence_note_relation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id) then
    raise exception 'Client inconnu dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence on public.notes_relation;
create trigger coherence before insert or update on public.notes_relation
  for each row execute function public.verifier_coherence_note_relation();

drop trigger if exists maj_updated_at on public.notes_relation;
create trigger maj_updated_at before update on public.notes_relation for each row execute function public.maj_updated_at();
drop trigger if exists journal_notes_relation on public.notes_relation;
create trigger journal_notes_relation after insert or update or delete on public.notes_relation for each row execute function public.journaliser();

alter table public.notes_relation enable row level security;
drop policy if exists lecture on public.notes_relation;
create policy lecture on public.notes_relation for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.notes_relation;
create policy ajout on public.notes_relation for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.notes_relation;
create policy modif on public.notes_relation for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.notes_relation to authenticated;

-- Reprise de la note existante du client (avant le déclencheur : pas de ligne de Suivi)
insert into public.notes_relation (espace_id, client_id, titre, contenu, created_by, created_at)
select c.espace_id, c.id, 'Note', c.note, null, coalesce(c.updated_at, c.created_at)
from public.clients c
where coalesce(btrim(c.note), '') <> ''
  and not exists (select 1 from public.notes_relation n where n.client_id = c.id);

-- Dépôt : une ligne dans le Suivi de chaque entreprise du client ; corbeille : la ligne suit
create or replace function public.suivi_note_relation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    insert into suivi (espace_id, client_id, entreprise_id, type, cote, texte, relation_id, lu_le, created_by)
    select new.espace_id, new.client_id, e.id, 'note', 'prestataire',
           'Dépôt d''une relation' || case when btrim(new.titre) <> '' then ' : ' || new.titre else '' end,
           new.id, now(), new.created_by
    from entreprises e
    where e.client_id = new.client_id and e.espace_id = new.espace_id and e.deleted_at is null;
  elsif new.deleted_at is distinct from old.deleted_at then
    update suivi set deleted_at = new.deleted_at
    where relation_id = new.id and (new.deleted_at is null) = (deleted_at is not null);
  elsif new.titre is distinct from old.titre then
    update suivi set texte = 'Dépôt d''une relation' || case when btrim(new.titre) <> '' then ' : ' || new.titre else '' end
    where relation_id = new.id;
  end if;
  return new;
end;
$$;
drop trigger if exists suivi_relation on public.notes_relation;
create trigger suivi_relation after insert or update on public.notes_relation
  for each row execute function public.suivi_note_relation();
