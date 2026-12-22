-- =====================================================================
-- Agrafe : migration 56
-- 1. Plusieurs e-mails par contact, chacun avec un libellé libre (perso, pro…).
--    contacts.email garde le premier, pour tout ce qui le lit déjà.
-- 2. La personne de l'onglet Coordonnées d'un client devient un vrai contact,
--    le « titulaire » (contacts_clients.titulaire) : prénom et nom séparés,
--    visible dans l'onglet Contacts. Ses changements sont reportés sur la fiche
--    client (rôle, téléphone, e-mail, et le nom s'il était le même).
-- Rejouable, uniquement des ajouts.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. E-mails des contacts
-- ---------------------------------------------------------------------
create table if not exists public.contacts_emails (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  contact_id  uuid not null references public.contacts (id) on delete cascade,
  email       text not null check (length(btrim(email)) > 0),
  libelle     text,
  ordre       integer not null default 0,
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index if not exists contacts_emails_par_contact on public.contacts_emails (contact_id, ordre) where deleted_at is null;

create or replace function public.verifier_coherence_contact_email()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from contacts where id = new.contact_id and espace_id = new.espace_id) then
    raise exception 'Contact inconnu dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence on public.contacts_emails;
create trigger coherence before insert or update on public.contacts_emails
  for each row execute function public.verifier_coherence_contact_email();
drop trigger if exists maj_updated_at on public.contacts_emails;
create trigger maj_updated_at before update on public.contacts_emails for each row execute function public.maj_updated_at();
drop trigger if exists journal_contacts_emails on public.contacts_emails;
create trigger journal_contacts_emails after insert or update or delete on public.contacts_emails for each row execute function public.journaliser();

alter table public.contacts_emails enable row level security;
drop policy if exists lecture on public.contacts_emails;
create policy lecture on public.contacts_emails for select to authenticated using (public.est_membre(espace_id));
drop policy if exists ajout on public.contacts_emails;
create policy ajout on public.contacts_emails for insert to authenticated with check (public.est_membre(espace_id));
drop policy if exists modif on public.contacts_emails;
create policy modif on public.contacts_emails for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id));
grant select, insert, update on public.contacts_emails to authenticated;

-- Reprise des e-mails existants (avant le déclencheur de recopie)
insert into public.contacts_emails (espace_id, contact_id, email, ordre)
select c.espace_id, c.id, btrim(c.email), 0
from public.contacts c
where coalesce(btrim(c.email), '') <> ''
  and not exists (select 1 from public.contacts_emails e where e.contact_id = c.id);

-- contacts.email = le premier e-mail de la liste
create or replace function public.recopier_email_contact()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_contact uuid := coalesce(new.contact_id, old.contact_id);
  v_email text;
begin
  select email into v_email from contacts_emails
   where contact_id = v_contact and deleted_at is null
   order by ordre, created_at limit 1;
  update contacts set email = v_email where id = v_contact and email is distinct from v_email;
  return null;
end;
$$;
drop trigger if exists recopier_email on public.contacts_emails;
create trigger recopier_email after insert or update or delete on public.contacts_emails
  for each row execute function public.recopier_email_contact();

-- ---------------------------------------------------------------------
-- 2. Titulaire : la personne de Coordonnées
-- ---------------------------------------------------------------------
alter table public.contacts_clients add column if not exists titulaire boolean not null default false;
create unique index if not exists contacts_clients_un_titulaire on public.contacts_clients (client_id) where titulaire;

-- « Thibault Ponthier » → prénom, nom ; au-delà de deux mots, tout reste dans le nom
create or replace function public._decouper_nom(p text, out prenom text, out nom text)
language sql
immutable
as $$
  select case when array_length(regexp_split_to_array(btrim(p), '\s+'), 1) = 2 then split_part(regexp_replace(btrim(p), '\s+', ' ', 'g'), ' ', 1) end,
         case when array_length(regexp_split_to_array(btrim(p), '\s+'), 1) = 2 then split_part(regexp_replace(btrim(p), '\s+', ' ', 'g'), ' ', 2) else btrim(p) end
$$;

-- Crée (ou retrouve) le titulaire d'un client
create or replace function public._installer_titulaire(p_client uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  c clients%rowtype;
  v_contact uuid;
  v_prenom text;
  v_nom text;
begin
  select * into c from clients where id = p_client;
  if not found then return null; end if;
  select contact_id into v_contact from contacts_clients where client_id = p_client and titulaire;
  if v_contact is not null then return v_contact; end if;

  -- Un contact du client porte déjà ce nom : il devient le titulaire
  select ct.id into v_contact
    from contacts ct
   where ct.espace_id = c.espace_id and ct.deleted_at is null
     and lower(btrim(concat_ws(' ', ct.prenom, ct.nom))) = lower(regexp_replace(btrim(c.nom), '\s+', ' ', 'g'))
     and (exists (select 1 from contacts_entreprises ce join entreprises e on e.id = ce.entreprise_id
                   where ce.contact_id = ct.id and e.client_id = c.id)
          or exists (select 1 from contacts_clients cc where cc.contact_id = ct.id and cc.client_id = c.id))
   order by ct.created_at
   limit 1;

  if v_contact is null then
    select d.prenom, d.nom into v_prenom, v_nom from _decouper_nom(c.nom) d;
    insert into contacts (espace_id, prenom, nom, fonction, telephone)
    values (c.espace_id, v_prenom, v_nom, c.role, c.telephone)
    returning id into v_contact;
  else
    update contacts set fonction = coalesce(c.role, fonction), telephone = coalesce(c.telephone, telephone)
     where id = v_contact;
  end if;

  if coalesce(btrim(c.email), '') <> ''
     and not exists (select 1 from contacts_emails where contact_id = v_contact and lower(email) = lower(btrim(c.email)) and deleted_at is null) then
    insert into contacts_emails (espace_id, contact_id, email, ordre)
    values (c.espace_id, v_contact, btrim(c.email),
            -- l'e-mail de la fiche client passe en premier
            coalesce((select min(ordre) - 1 from contacts_emails where contact_id = v_contact and deleted_at is null), 0));
  end if;

  insert into contacts_clients (contact_id, client_id, espace_id, titulaire)
  values (v_contact, c.id, c.espace_id, true)
  on conflict (contact_id, client_id) do update set titulaire = true;
  -- rattaché aux entreprises du client
  insert into contacts_entreprises (contact_id, entreprise_id, espace_id)
  select v_contact, e.id, e.espace_id from entreprises e
   where e.client_id = c.id and e.deleted_at is null
     and not exists (select 1 from contacts_entreprises x where x.contact_id = v_contact and x.entreprise_id = e.id);
  return v_contact;
end;
$$;

-- Clients existants
do $$
declare r record;
begin
  for r in select id from public.clients where deleted_at is null loop
    perform public._installer_titulaire(r.id);
  end loop;
end;
$$;

-- Nouveau client : son titulaire est créé aussitôt
create or replace function public.titulaire_nouveau_client()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform _installer_titulaire(new.id);
  return null;
end;
$$;
drop trigger if exists titulaire on public.clients;
create trigger titulaire after insert on public.clients
  for each row execute function public.titulaire_nouveau_client();

-- Le titulaire change : la fiche client suit
create or replace function public.reporter_titulaire()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if pg_trigger_depth() > 2 then return null; end if;
  update clients cl
     set role = new.fonction,
         telephone = new.telephone,
         email = new.email,
         nom = case
                 when lower(btrim(cl.nom)) = lower(btrim(concat_ws(' ', old.prenom, old.nom)))
                      and btrim(concat_ws(' ', new.prenom, new.nom)) <> ''
                 then btrim(concat_ws(' ', new.prenom, new.nom))
                 else cl.nom
               end
   where cl.id in (select client_id from contacts_clients where contact_id = new.id and titulaire)
     and (cl.role is distinct from new.fonction or cl.telephone is distinct from new.telephone
          or cl.email is distinct from new.email
          or (lower(btrim(cl.nom)) = lower(btrim(concat_ws(' ', old.prenom, old.nom)))
              and cl.nom is distinct from btrim(concat_ws(' ', new.prenom, new.nom))));
  return null;
end;
$$;
drop trigger if exists reporter_titulaire on public.contacts;
create trigger reporter_titulaire after update of prenom, nom, fonction, telephone, email on public.contacts
  for each row execute function public.reporter_titulaire();
