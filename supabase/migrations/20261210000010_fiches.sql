-- =====================================================================
-- Agrafe : migration 10, module Fiches
-- Fiches types (modèles de fiche entreprise et fiche client), rubriques,
-- champs personnalisés et leurs choix, valeurs ; contacts (salariés d'une
-- entreprise ou contacts du réseau), organismes et liens.
-- Migration additive et rejouable (on peut l'exécuter deux fois sans dégât) :
-- aucune table existante n'est supprimée ni vidée,
-- la gestion des temps n'est pas touchée.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Colonnes ajoutées aux fiches existantes
-- ---------------------------------------------------------------------
alter table public.clients
  add column if not exists telephone  text,
  add column if not exists email      text,
  add column if not exists date_debut date;

alter table public.entreprises
  add column if not exists telephone      text,
  add column if not exists email          text,
  add column if not exists distance_ar_km numeric(7, 1) check (distance_ar_km is null or distance_ar_km >= 0);

-- L'adresse et la distance appartiennent désormais à l'entreprise :
-- on recopie celles du client sur son entreprise par défaut (sans rien effacer côté client)
update public.entreprises e
   set adresse = coalesce(e.adresse, c.adresse),
       distance_ar_km = coalesce(e.distance_ar_km, c.distance_ar_km)
  from public.clients c
 where c.entreprise_defaut_id = e.id
   and (e.adresse is null or e.distance_ar_km is null);

-- ---------------------------------------------------------------------
-- 2. Fiches types, rubriques, champs, choix
-- ---------------------------------------------------------------------
create table if not exists public.fiches_types (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  cible       text not null check (cible in ('client', 'entreprise')),
  nom         text not null check (length(trim(nom)) > 0),
  par_defaut  boolean not null default false,
  ordre       integer not null default 0,
  origine     text,                       -- 'viticole' : fournie par le pack
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  archived_at timestamptz,
  deleted_at  timestamptz
);
alter table public.fiches_types add column if not exists origine text;
create index if not exists fiches_types_par_espace on public.fiches_types (espace_id) where deleted_at is null;
create unique index if not exists fiches_types_un_defaut on public.fiches_types (espace_id, cible)
  where par_defaut and deleted_at is null;

alter table public.entreprises
  add column if not exists fiche_type_id uuid references public.fiches_types (id) on delete set null;

create table if not exists public.rubriques (
  id             uuid primary key default gen_random_uuid(),
  espace_id      uuid not null references public.espaces (id) on delete cascade,
  fiche_type_id  uuid not null references public.fiches_types (id) on delete cascade,
  nom            text not null check (length(trim(nom)) > 0),
  ordre          integer not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  deleted_at     timestamptz
);
create index if not exists rubriques_par_fiche on public.rubriques (fiche_type_id) where deleted_at is null;

-- cle : le champ est rangé dans une colonne de l'entreprise (adresse, distance…)
-- au lieu de la table des valeurs, pour rester utilisable par le reste de l'application
create table if not exists public.champs (
  id              uuid primary key default gen_random_uuid(),
  espace_id       uuid not null references public.espaces (id) on delete cascade,
  rubrique_id     uuid not null references public.rubriques (id) on delete cascade,
  nom             text not null check (length(trim(nom)) > 0),
  type            text not null default 'texte' check (type in (
                    'texte', 'texte_long', 'telephone', 'email', 'lien', 'adresse',
                    'nombre', 'date', 'liste', 'choix_multiples')),
  cle             text check (cle in ('siret', 'adresse', 'distance_ar_km', 'telephone', 'email')),
  visible_client  boolean not null default true,
  ordre           integer not null default 0,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  archived_at     timestamptz,
  deleted_at      timestamptz
);
create index if not exists champs_par_rubrique on public.champs (rubrique_id) where deleted_at is null;

create table if not exists public.options_champs (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  champ_id    uuid not null references public.champs (id) on delete cascade,
  libelle     text not null check (length(trim(libelle)) > 0),
  ordre       integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  archived_at timestamptz,
  deleted_at  timestamptz
);
create index if not exists options_par_champ on public.options_champs (champ_id) where deleted_at is null;

-- Valeur d'un champ pour une fiche (cible_id = id du client ou de l'entreprise).
-- Liste : l'id du choix (texte) ; choix multiples : tableau d'ids ; sinon le texte saisi.
create table if not exists public.valeurs_champs (
  champ_id    uuid not null references public.champs (id) on delete cascade,
  cible_id    uuid not null,
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  valeur      jsonb,
  updated_at  timestamptz not null default now(),
  primary key (champ_id, cible_id)
);
create index if not exists valeurs_par_cible on public.valeurs_champs (cible_id);

-- ---------------------------------------------------------------------
-- 3. Contacts, organismes, liens
-- ---------------------------------------------------------------------
create table if not exists public.organismes (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  nom         text not null check (length(trim(nom)) > 0),
  type        text,
  adresse     text,
  telephone   text,
  email       text,
  note        text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  archived_at timestamptz,
  deleted_at  timestamptz
);
create index if not exists organismes_par_espace on public.organismes (espace_id) where deleted_at is null;

-- reseau = contact du réseau (partenaire) ; sinon salarié d'une ou plusieurs entreprises
create table if not exists public.contacts (
  id           uuid primary key default gen_random_uuid(),
  espace_id    uuid not null references public.espaces (id) on delete cascade,
  prenom       text,
  nom          text not null check (length(trim(nom)) > 0),
  fonction     text,
  telephone    text,
  email        text,
  note         text,
  organisme_id uuid references public.organismes (id) on delete set null,
  reseau       boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  archived_at  timestamptz,
  deleted_at   timestamptz
);
create index if not exists contacts_par_espace on public.contacts (espace_id) where deleted_at is null;

create table if not exists public.contacts_entreprises (
  contact_id    uuid not null references public.contacts (id) on delete cascade,
  entreprise_id uuid not null references public.entreprises (id) on delete cascade,
  espace_id     uuid not null references public.espaces (id) on delete cascade,
  role          text,
  created_at    timestamptz not null default now(),
  primary key (contact_id, entreprise_id)
);

create table if not exists public.contacts_clients (
  contact_id  uuid not null references public.contacts (id) on delete cascade,
  client_id   uuid not null references public.clients (id) on delete cascade,
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  contexte    text,
  created_at  timestamptz not null default now(),
  primary key (contact_id, client_id)
);

-- ---------------------------------------------------------------------
-- 4. Cohérence : tout ce qui est relié appartient au même espace
-- ---------------------------------------------------------------------
create or replace function public.verifier_coherence_fiches()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cible text;
begin
  if tg_table_name = 'rubriques' then
    if not exists (select 1 from fiches_types where id = new.fiche_type_id and espace_id = new.espace_id) then
      raise exception 'Fiche type inconnue dans cet espace';
    end if;
  elsif tg_table_name = 'champs' then
    if not exists (select 1 from rubriques where id = new.rubrique_id and espace_id = new.espace_id) then
      raise exception 'Rubrique inconnue dans cet espace';
    end if;
  elsif tg_table_name = 'options_champs' then
    if not exists (select 1 from champs where id = new.champ_id and espace_id = new.espace_id) then
      raise exception 'Champ inconnu dans cet espace';
    end if;
  elsif tg_table_name = 'valeurs_champs' then
    select f.cible into v_cible
      from champs c join rubriques r on r.id = c.rubrique_id join fiches_types f on f.id = r.fiche_type_id
     where c.id = new.champ_id and c.espace_id = new.espace_id;
    if v_cible is null then
      raise exception 'Champ inconnu dans cet espace';
    end if;
    if v_cible = 'entreprise' and not exists (select 1 from entreprises where id = new.cible_id and espace_id = new.espace_id)
       or v_cible = 'client' and not exists (select 1 from clients where id = new.cible_id and espace_id = new.espace_id) then
      raise exception 'Fiche inconnue dans cet espace';
    end if;
    new.updated_at := now();
  elsif tg_table_name = 'contacts' then
    if new.organisme_id is not null and not exists (select 1 from organismes where id = new.organisme_id and espace_id = new.espace_id) then
      raise exception 'Organisme inconnu dans cet espace';
    end if;
  elsif tg_table_name = 'contacts_entreprises' then
    if not exists (select 1 from contacts where id = new.contact_id and espace_id = new.espace_id)
       or not exists (select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id) then
      raise exception 'Contact ou entreprise inconnu dans cet espace';
    end if;
  elsif tg_table_name = 'contacts_clients' then
    if not exists (select 1 from contacts where id = new.contact_id and espace_id = new.espace_id)
       or not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id) then
      raise exception 'Contact ou client inconnu dans cet espace';
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.verifier_fiche_type_entreprise()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.fiche_type_id is not null and not exists (
    select 1 from fiches_types where id = new.fiche_type_id and espace_id = new.espace_id and cible = 'entreprise'
  ) then
    raise exception 'Fiche type inconnue dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists fiche_type on public.entreprises;
create trigger fiche_type before insert or update of fiche_type_id on public.entreprises
  for each row execute function public.verifier_fiche_type_entreprise();

do $$
declare
  t text;
begin
  foreach t in array array['rubriques', 'champs', 'options_champs', 'valeurs_champs', 'contacts', 'contacts_entreprises', 'contacts_clients'] loop
    execute format('drop trigger if exists coherence on public.%I', t);
    execute format('create trigger coherence before insert or update on public.%I for each row execute function public.verifier_coherence_fiches()', t);
  end loop;
  foreach t in array array['fiches_types', 'rubriques', 'champs', 'options_champs', 'organismes', 'contacts'] loop
    execute format('drop trigger if exists maj_updated_at on public.%I', t);
    execute format('create trigger maj_updated_at before update on public.%I for each row execute function public.maj_updated_at()', t);
  end loop;
  foreach t in array array['fiches_types', 'rubriques', 'champs', 'options_champs', 'valeurs_champs', 'organismes', 'contacts', 'contacts_entreprises', 'contacts_clients'] loop
    execute format('drop trigger if exists journal_%s on public.%I', t, t);
    execute format('create trigger journal_%s after insert or update or delete on public.%I for each row execute function public.journaliser()', t, t);
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists lecture on public.%I', t);
    execute format('create policy lecture on public.%I for select to authenticated using (public.est_membre(espace_id))', t);
    execute format('drop policy if exists ajout on public.%I', t);
    execute format('create policy ajout on public.%I for insert to authenticated with check (public.est_membre(espace_id))', t);
    execute format('drop policy if exists modif on public.%I', t);
    execute format('create policy modif on public.%I for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id))', t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
  -- Les liens se défont (retirer un contact d'une entreprise) : effacement permis, journalisé
  foreach t in array array['contacts_entreprises', 'contacts_clients'] loop
    execute format('drop policy if exists retrait on public.%I', t);
    execute format('create policy retrait on public.%I for delete to authenticated using (public.est_membre(espace_id))', t);
    execute format('grant delete on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 5. Fiches types par défaut (une seule fois par espace)
-- ---------------------------------------------------------------------
create or replace function public._ajouter_champ(p_espace uuid, p_rubrique uuid, p_nom text, p_type text, p_ordre int,
                                                p_cle text default null, p_visible boolean default true, p_options text[] default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
  i int;
begin
  insert into champs (espace_id, rubrique_id, nom, type, cle, visible_client, ordre)
  values (p_espace, p_rubrique, p_nom, p_type, p_cle, p_visible, p_ordre)
  returning id into v_id;
  if p_options is not null then
    for i in 1 .. array_length(p_options, 1) loop
      insert into options_champs (espace_id, champ_id, libelle, ordre) values (p_espace, v_id, p_options[i], i);
    end loop;
  end if;
  return v_id;
end;
$$;
revoke all on function public._ajouter_champ(uuid, uuid, text, text, int, text, boolean, text[]) from public, anon, authenticated;

-- Fiche type Viticole, fournie par le pack (à l'installation ou à l'activation du pack)
create or replace function public._installer_fiche_viticole(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_f uuid;
  v_r uuid;
begin
  update fiches_types set par_defaut = false where espace_id = p_espace and cible = 'entreprise' and par_defaut;
  insert into fiches_types (espace_id, cible, nom, par_defaut, ordre, origine) values (p_espace, 'entreprise', 'Viticole', true, 2, 'viticole') returning id into v_f;
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Identité', 1) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Type', 'liste', 1, null, true, array['Négociant vinificateur', 'Cave particulière', 'Coopérative']);
  perform _ajouter_champ(p_espace, v_r, 'Statut', 'liste', 2, null, true, array['SAS', 'SARL', 'EARL', 'SCEA', 'EI']);
  perform _ajouter_champ(p_espace, v_r, 'SIRET', 'texte', 3, 'siret');
  perform _ajouter_champ(p_espace, v_r, 'N° TVA', 'texte', 4);
  perform _ajouter_champ(p_espace, v_r, 'Lien Pappers', 'lien', 5, null, false);
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Coordonnées', 2) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Adresse', 'adresse', 1, 'adresse');
  perform _ajouter_champ(p_espace, v_r, 'Distance aller-retour (km)', 'nombre', 2, 'distance_ar_km', false);
  perform _ajouter_champ(p_espace, v_r, 'Téléphone', 'telephone', 3, 'telephone');
  perform _ajouter_champ(p_espace, v_r, 'E-mail', 'email', 4, 'email');
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Douanes', 3) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'CVI', 'texte', 1);
  perform _ajouter_champ(p_espace, v_r, 'N° d''accise', 'texte', 2);
  perform _ajouter_champ(p_espace, v_r, 'EORI', 'texte', 3);
  perform _ajouter_champ(p_espace, v_r, 'Identifiant douane', 'texte', 4, null, false);
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Fonctionnement', 4) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Interprofession', 'texte', 1);
  perform _ajouter_champ(p_espace, v_r, 'Logiciel utilisé', 'texte', 2, null, false);
  perform _ajouter_champ(p_espace, v_r, 'Fonctionnement', 'texte_long', 3, null, false);
end;
$$;
revoke all on function public._installer_fiche_viticole(uuid) from public, anon, authenticated;

create or replace function public.installer_fiches_types(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_viti boolean;
  v_f uuid;
  v_r uuid;
  v_def uuid;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  -- Verrou : deux appels simultanés n'installent pas deux fois
  perform pg_advisory_xact_lock(hashtext('fiches_types:' || p_espace::text));
  if exists (select 1 from fiches_types where espace_id = p_espace) then
    return;
  end if;
  select coalesce(pack = 'viticole', false) into v_viti from espaces where id = p_espace;

  -- Fiche client
  insert into fiches_types (espace_id, cible, nom, par_defaut, ordre) values (p_espace, 'client', 'Fiche client', true, 0) returning id into v_f;
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_f, 'Informations', 1);

  -- Fiche entreprise par défaut
  insert into fiches_types (espace_id, cible, nom, par_defaut, ordre) values (p_espace, 'entreprise', 'Par défaut', true, 1) returning id into v_def;
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_def, 'Identité', 1) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'SIRET', 'texte', 1, 'siret');
  perform _ajouter_champ(p_espace, v_r, 'N° TVA', 'texte', 2);
  perform _ajouter_champ(p_espace, v_r, 'Lien Pappers', 'lien', 3, null, false);
  insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (p_espace, v_def, 'Coordonnées', 2) returning id into v_r;
  perform _ajouter_champ(p_espace, v_r, 'Adresse', 'adresse', 1, 'adresse');
  perform _ajouter_champ(p_espace, v_r, 'Distance aller-retour (km)', 'nombre', 2, 'distance_ar_km', false);
  perform _ajouter_champ(p_espace, v_r, 'Téléphone', 'telephone', 3, 'telephone');
  perform _ajouter_champ(p_espace, v_r, 'E-mail', 'email', 4, 'email');

  if v_viti then
    perform _installer_fiche_viticole(p_espace);
  end if;
end;
$$;
revoke all on function public.installer_fiches_types(uuid) from public, anon;
grant execute on function public.installer_fiches_types(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 6. Dupliquer une fiche type (« Viticole » → « Viticole 2 »)
-- ---------------------------------------------------------------------
create or replace function public.dupliquer_fiche_type(p_fiche uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_src fiches_types%rowtype;
  v_new uuid;
  v_nom text;
  n int := 2;
  r record;
  c record;
  v_r uuid;
  v_c uuid;
begin
  select * into v_src from fiches_types where id = p_fiche and deleted_at is null;
  if not found or not public.est_membre(v_src.espace_id) then
    raise exception 'Fiche type introuvable';
  end if;
  loop
    v_nom := v_src.nom || ' ' || n;
    exit when not exists (select 1 from fiches_types where espace_id = v_src.espace_id and lower(nom) = lower(v_nom) and deleted_at is null);
    n := n + 1;
  end loop;
  insert into fiches_types (espace_id, cible, nom, par_defaut, ordre)
  values (v_src.espace_id, v_src.cible, v_nom, false, v_src.ordre + 1) returning id into v_new;
  for r in select * from rubriques where fiche_type_id = p_fiche and deleted_at is null order by ordre loop
    insert into rubriques (espace_id, fiche_type_id, nom, ordre) values (r.espace_id, v_new, r.nom, r.ordre) returning id into v_r;
    for c in select * from champs where rubrique_id = r.id and deleted_at is null order by ordre loop
      insert into champs (espace_id, rubrique_id, nom, type, cle, visible_client, ordre, archived_at)
      values (c.espace_id, v_r, c.nom, c.type, c.cle, c.visible_client, c.ordre, c.archived_at) returning id into v_c;
      insert into options_champs (espace_id, champ_id, libelle, ordre, archived_at)
      select espace_id, v_c, libelle, ordre, archived_at from options_champs where champ_id = c.id and deleted_at is null;
    end loop;
  end loop;
  return v_new;
end;
$$;
revoke all on function public.dupliquer_fiche_type(uuid) from public, anon;
grant execute on function public.dupliquer_fiche_type(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 7. Mettre une fiche type par défaut (une seule par cible)
-- ---------------------------------------------------------------------
create or replace function public.fiche_type_par_defaut(p_fiche uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v fiches_types%rowtype;
begin
  select * into v from fiches_types where id = p_fiche and deleted_at is null;
  if not found or not public.est_membre(v.espace_id) then
    raise exception 'Fiche type introuvable';
  end if;
  update fiches_types set par_defaut = false where espace_id = v.espace_id and cible = v.cible and par_defaut and id <> p_fiche;
  update fiches_types set par_defaut = true where id = p_fiche;
end;
$$;
revoke all on function public.fiche_type_par_defaut(uuid) from public, anon;
grant execute on function public.fiche_type_par_defaut(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 8. Retirer un choix de liste déjà utilisé
-- p_actions : [{"cible_id": "...", "action": "remplacer|conserver|supprimer", "par": "<id du choix>"}]
-- Si au moins une fiche le conserve, le choix est archivé (plus proposé,
-- toujours affiché là où il est) ; sinon il part dans la corbeille.
-- ---------------------------------------------------------------------
create or replace function public.retirer_option(p_option uuid, p_actions jsonb)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_opt options_champs%rowtype;
  v_type text;
  a jsonb;
  v_cible uuid;
  v_action text;
  v_par text;
  v_garde boolean := false;
  v_valeur jsonb;
begin
  select * into v_opt from options_champs where id = p_option and deleted_at is null;
  if not found or not public.est_membre(v_opt.espace_id) then
    raise exception 'Choix introuvable';
  end if;
  select type into v_type from champs where id = v_opt.champ_id;

  for a in select * from jsonb_array_elements(coalesce(p_actions, '[]'::jsonb)) loop
    v_cible := (a ->> 'cible_id')::uuid;
    v_action := a ->> 'action';
    v_par := a ->> 'par';
    if v_action = 'conserver' then
      v_garde := true;
      continue;
    end if;
    if v_action = 'remplacer' and (v_par is null or not exists (
         select 1 from options_champs where id = v_par::uuid and champ_id = v_opt.champ_id and deleted_at is null and id <> p_option)) then
      raise exception 'Choix de remplacement inconnu';
    end if;
    select valeur into v_valeur from valeurs_champs where champ_id = v_opt.champ_id and cible_id = v_cible;
    if v_type = 'choix_multiples' then
      v_valeur := coalesce((select jsonb_agg(x) from jsonb_array_elements_text(coalesce(v_valeur, '[]'::jsonb)) x where x <> p_option::text), '[]'::jsonb);
      if v_action = 'remplacer' and not v_valeur ? v_par then
        v_valeur := v_valeur || to_jsonb(v_par);
      end if;
    else
      v_valeur := case when v_action = 'remplacer' then to_jsonb(v_par) else null end;
    end if;
    update valeurs_champs set valeur = v_valeur where champ_id = v_opt.champ_id and cible_id = v_cible;
  end loop;

  if v_garde then
    update options_champs set archived_at = now() where id = p_option;
    return 'archive';
  end if;
  -- Fiches non citées qui utilisent encore ce choix : on le garde par prudence
  if exists (
    select 1 from valeurs_champs
     where champ_id = v_opt.champ_id
       and (valeur = to_jsonb(p_option::text) or (jsonb_typeof(valeur) = 'array' and valeur ? p_option::text))
  ) then
    update options_champs set archived_at = now() where id = p_option;
    return 'archive';
  end if;
  update options_champs set deleted_at = now() where id = p_option;
  return 'corbeille';
end;
$$;
revoke all on function public.retirer_option(uuid, jsonb) from public, anon;
grant execute on function public.retirer_option(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------
-- 9. Activer ou désactiver le pack viticole (administrateur de l'espace)
-- Activation : la fiche type Viticole est créée (ou désarchivée) et passe par défaut.
-- Désactivation : elle est archivée, rien n'est supprimé ; les entreprises
-- qui l'utilisaient la retrouvent à la réactivation.
-- ---------------------------------------------------------------------
create or replace function public.activer_pack(p_espace uuid, p_pack text, p_actif boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.est_admin(p_espace) then
    raise exception 'Seul un administrateur de l''espace peut changer de pack';
  end if;
  if p_pack <> 'viticole' then
    raise exception 'Pack inconnu';
  end if;
  perform installer_fiches_types(p_espace);
  if p_actif then
    update espaces set pack = 'viticole' where id = p_espace;
    if exists (select 1 from fiches_types where espace_id = p_espace and origine = 'viticole' and deleted_at is null) then
      update fiches_types set archived_at = null where espace_id = p_espace and origine = 'viticole' and deleted_at is null;
    else
      perform _installer_fiche_viticole(p_espace);
    end if;
  else
    update espaces set pack = null where id = p_espace;
    update fiches_types set archived_at = now(), par_defaut = false
     where espace_id = p_espace and origine = 'viticole' and deleted_at is null;
    if not exists (select 1 from fiches_types where espace_id = p_espace and cible = 'entreprise' and par_defaut and deleted_at is null) then
      update fiches_types set par_defaut = true
       where id = (select id from fiches_types where espace_id = p_espace and cible = 'entreprise'
                     and archived_at is null and deleted_at is null order by ordre limit 1);
    end if;
  end if;
end;
$$;
revoke all on function public.activer_pack(uuid, text, boolean) from public, anon;
grant execute on function public.activer_pack(uuid, text, boolean) to authenticated;

-- ---------------------------------------------------------------------
-- 10. Espace prestataire : coordonnées du cabinet (utiles aux clients)
-- et modules activés. Modifiables par un administrateur de l'espace.
-- ---------------------------------------------------------------------
alter table public.espaces
  add column if not exists siret      text,
  add column if not exists tva        text,
  add column if not exists adresse    text,
  add column if not exists telephone  text,
  add column if not exists email      text,
  add column if not exists site_web   text,
  add column if not exists modules    text[] not null default '{}';

-- Fiche Viticole créée par une première version de cette migration : rattachée au pack
update public.fiches_types set origine = 'viticole'
 where cible = 'entreprise' and nom = 'Viticole' and origine is null;
