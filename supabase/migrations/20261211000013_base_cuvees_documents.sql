-- =====================================================================
-- Agrafe : migration 13
--   1. Base de données : onglets, colonnes et lignes gérés par l'utilisateur
--      (pack viticole : Appellations, Cépages, Codes DAE, Codes récolte)
--   2. Cuvées des entreprises (pack viticole)
--   3. Documents : dossiers et documents ; cahiers des charges (pack viticole)
-- Rejouable, uniquement des ajouts. Rien n'est effacé : corbeille et archives.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Base de données
-- ---------------------------------------------------------------------
create table if not exists public.bases_onglets (
  id           uuid primary key default gen_random_uuid(),
  espace_id    uuid not null references public.espaces (id) on delete cascade,
  nom          text not null check (length(trim(nom)) > 0),
  ordre        integer not null default 0,
  origine      text,                         -- 'appellations', 'cepages', 'codes_dae', 'codes_recolte' (pack viticole)
  archived_at  timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz
);
create index if not exists bases_onglets_par_espace on public.bases_onglets (espace_id) where deleted_at is null;

create table if not exists public.bases_colonnes (
  id             uuid primary key default gen_random_uuid(),
  espace_id      uuid not null references public.espaces (id) on delete cascade,
  onglet_id      uuid not null references public.bases_onglets (id) on delete cascade,
  nom            text not null check (length(trim(nom)) > 0),
  type           text not null default 'texte' check (type in ('texte', 'nombre', 'liste', 'lien', 'code')),
  cle            text,                       -- rôle connu (appellation, couleur, contenant, code_douane…)
  onglet_lie_id  uuid references public.bases_onglets (id) on delete set null,
  options        text[] not null default '{}',
  ordre          integer not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  deleted_at     timestamptz
);
create index if not exists bases_colonnes_par_onglet on public.bases_colonnes (onglet_id) where deleted_at is null;

create table if not exists public.bases_lignes (
  id          uuid primary key default gen_random_uuid(),
  espace_id   uuid not null references public.espaces (id) on delete cascade,
  onglet_id   uuid not null references public.bases_onglets (id) on delete cascade,
  valeurs     jsonb not null default '{}'::jsonb,   -- { colonne_id: valeur } ; lien = id de la ligne liée
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index if not exists bases_lignes_par_onglet on public.bases_lignes (onglet_id) where deleted_at is null;

-- ---------------------------------------------------------------------
-- 2. Cuvées
-- ---------------------------------------------------------------------
create table if not exists public.cuvees (
  id              uuid primary key default gen_random_uuid(),
  espace_id       uuid not null references public.espaces (id) on delete cascade,
  client_id       uuid references public.clients (id) on delete cascade,
  entreprise_id   uuid not null references public.entreprises (id) on delete cascade,
  nom             text not null check (length(trim(nom)) > 0),
  millesime       text,
  tav             numeric(5, 2),
  appellation_id  uuid references public.bases_lignes (id) on delete set null,
  couleur         text,
  type            text,
  contenant       text,
  format          text,
  bio             boolean not null default false,
  note            text,
  archived_at     timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz
);
create index if not exists cuvees_par_entreprise on public.cuvees (entreprise_id) where deleted_at is null;

-- ---------------------------------------------------------------------
-- 3. Documents
-- ---------------------------------------------------------------------
create table if not exists public.dossiers (
  id           uuid primary key default gen_random_uuid(),
  espace_id    uuid not null references public.espaces (id) on delete cascade,
  nom          text not null check (length(trim(nom)) > 0),
  ordre        integer not null default 0,
  archived_at  timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz
);

create table if not exists public.documents (
  id             uuid primary key default gen_random_uuid(),
  espace_id      uuid not null references public.espaces (id) on delete cascade,
  dossier_id     uuid references public.dossiers (id) on delete set null,
  client_id      uuid references public.clients (id) on delete set null,   -- vide : tous les clients
  titre          text not null check (length(trim(titre)) > 0),
  contenu        text not null default '',                                  -- texte mis en forme (Markdown)
  etiquettes     text[] not null default '{}',
  origine        text,                                                      -- 'notion' pour un import
  archived_at    timestamptz,
  created_by     uuid default auth.uid(),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  deleted_at     timestamptz
);
create index if not exists documents_par_espace on public.documents (espace_id) where deleted_at is null;

create table if not exists public.cahiers_charges (
  id           uuid primary key default gen_random_uuid(),
  espace_id    uuid not null references public.espaces (id) on delete cascade,
  nom          text not null check (length(trim(nom)) > 0),
  version      text,
  fichier_id   uuid references public.fichiers (id) on delete set null,
  resume       text not null default '',
  archived_at  timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz
);

-- ---------------------------------------------------------------------
-- 4. Cohérence : tout reste dans le même espace
-- ---------------------------------------------------------------------
create or replace function public.verifier_coherence_base()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name in ('bases_colonnes', 'bases_lignes') then
    if not exists (select 1 from bases_onglets where id = new.onglet_id and espace_id = new.espace_id) then
      raise exception 'Onglet inconnu dans cet espace';
    end if;
    if tg_table_name = 'bases_colonnes' then
      if new.onglet_lie_id is not null
         and not exists (select 1 from bases_onglets where id = new.onglet_lie_id and espace_id = new.espace_id) then
        raise exception 'Onglet lié inconnu dans cet espace';
      end if;
    end if;
  elsif tg_table_name = 'cuvees' then
    if not exists (select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id
                     and (new.client_id is null or client_id = new.client_id)) then
      raise exception 'Entreprise inconnue dans cet espace';
    end if;
    if new.appellation_id is not null and not exists (select 1 from bases_lignes where id = new.appellation_id and espace_id = new.espace_id) then
      raise exception 'Appellation inconnue dans cet espace';
    end if;
  elsif tg_table_name = 'documents' then
    if new.dossier_id is not null and not exists (select 1 from dossiers where id = new.dossier_id and espace_id = new.espace_id) then
      raise exception 'Dossier inconnu dans cet espace';
    end if;
    if new.client_id is not null and not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id) then
      raise exception 'Client inconnu dans cet espace';
    end if;
  elsif tg_table_name = 'cahiers_charges' then
    if new.fichier_id is not null and not exists (select 1 from fichiers where id = new.fichier_id and espace_id = new.espace_id) then
      raise exception 'Fichier inconnu dans cet espace';
    end if;
  end if;
  return new;
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array['bases_onglets', 'bases_colonnes', 'bases_lignes', 'cuvees', 'dossiers', 'documents', 'cahiers_charges'] loop
    if t not in ('bases_onglets', 'dossiers') then
      execute format('drop trigger if exists coherence on public.%I', t);
      execute format('create trigger coherence before insert or update on public.%I for each row execute function public.verifier_coherence_base()', t);
    end if;
    execute format('drop trigger if exists maj_updated_at on public.%I', t);
    execute format('create trigger maj_updated_at before update on public.%I for each row execute function public.maj_updated_at()', t);
    -- Les lignes de la base peuvent être des dizaines de milliers (imports) : pas de journal ligne à ligne
    if t <> 'bases_lignes' then
      execute format('drop trigger if exists journal_%s on public.%I', t, t);
      execute format('create trigger journal_%s after insert or update or delete on public.%I for each row execute function public.journaliser()', t, t);
    end if;
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists lecture on public.%I', t);
    execute format('create policy lecture on public.%I for select to authenticated using (public.est_membre(espace_id))', t);
    execute format('drop policy if exists ajout on public.%I', t);
    execute format('create policy ajout on public.%I for insert to authenticated with check (public.est_membre(espace_id))', t);
    execute format('drop policy if exists modif on public.%I', t);
    execute format('create policy modif on public.%I for update to authenticated using (public.est_membre(espace_id)) with check (public.est_membre(espace_id))', t);
    execute format('grant select, insert, update on public.%I to authenticated', t);
  end loop;
end;
$$;

-- Suppression d'une ligne de la base : inscrite au journal (mise à la corbeille)
create or replace function public.journal_base_ligne()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.deleted_at is not null and old.deleted_at is null then
    insert into journal (espace_id, user_id, action, table_nom, ligne_id, details)
    values (new.espace_id, auth.uid(), 'corbeille', 'bases_lignes', new.id::text, jsonb_build_object('valeurs', old.valeurs));
  end if;
  return new;
end;
$$;
drop trigger if exists journal_corbeille on public.bases_lignes;
create trigger journal_corbeille after update of deleted_at on public.bases_lignes
  for each row execute function public.journal_base_ligne();

-- ---------------------------------------------------------------------
-- 5. Pack viticole : base de départ (onglets, colonnes, cépages)
-- ---------------------------------------------------------------------
create or replace function public._installer_base_viticole(p_espace uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_app uuid; v_cep uuid; v_dae uuid; v_rec uuid;
  v_nom uuid; v_coul uuid;
  c record;
begin
  -- Déjà installée (éventuellement archivée) : on la ressort telle quelle
  if exists (select 1 from bases_onglets where espace_id = p_espace and origine is not null and deleted_at is null) then
    update bases_onglets set archived_at = null where espace_id = p_espace and origine is not null and deleted_at is null;
    return;
  end if;

  insert into bases_onglets (espace_id, nom, ordre, origine) values (p_espace, 'Appellations', 1, 'appellations') returning id into v_app;
  insert into bases_onglets (espace_id, nom, ordre, origine) values (p_espace, 'Cépages', 2, 'cepages') returning id into v_cep;
  insert into bases_onglets (espace_id, nom, ordre, origine) values (p_espace, 'Codes DAE', 3, 'codes_dae') returning id into v_dae;
  insert into bases_onglets (espace_id, nom, ordre, origine) values (p_espace, 'Codes récolte', 4, 'codes_recolte') returning id into v_rec;

  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, ordre) values (p_espace, v_app, 'Appellation', 'texte', 'nom', 1);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre) values (p_espace, v_app, 'SIQO', 'liste', 'siqo', array['AOP', 'IGP', 'VSIG'], 2);

  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, ordre) values (p_espace, v_cep, 'Cépage', 'texte', 'nom', 1) returning id into v_nom;
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre) values (p_espace, v_cep, 'Couleur', 'liste', 'couleur', array['Noir', 'Blanc', 'Gris', 'Rose'], 2) returning id into v_coul;

  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, onglet_lie_id, ordre) values (p_espace, v_dae, 'Appellation', 'lien', 'appellation', v_app, 1);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre) values (p_espace, v_dae, 'Couleur', 'liste', 'couleur', array['Blanc', 'Rouge', 'Rosé', 'Ambré', 'Tuilé'], 2);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre) values (p_espace, v_dae, 'Type', 'liste', 'type', array['Tranquille', 'Vin doux naturel', 'Effervescent'], 3);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre) values (p_espace, v_dae, 'Contenant', 'liste', 'contenant', array['Moins de 2 L', '2 à 10 L', 'Plus de 10 L'], 4);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, ordre) values (p_espace, v_dae, 'Code douane', 'code', 'code_douane', 5);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, ordre) values (p_espace, v_dae, 'Code interpro', 'code', 'code_interpro', 6);

  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre) values (p_espace, v_rec, 'SIQO', 'liste', 'siqo', array['AOP', 'IGP', 'VSIG'], 1);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, onglet_lie_id, ordre) values (p_espace, v_rec, 'Appellation', 'lien', 'appellation', v_app, 2);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, options, ordre) values (p_espace, v_rec, 'Couleur', 'liste', 'couleur', array['Blanc', 'Rouge', 'Rosé', 'Ambré', 'Tuilé'], 3);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, onglet_lie_id, ordre) values (p_espace, v_rec, 'Cépage', 'lien', 'cepage', v_cep, 4);
  insert into bases_colonnes (espace_id, onglet_id, nom, type, cle, ordre) values (p_espace, v_rec, 'Code INAO', 'code', 'code_inao', 5);

  -- Cépages courants (la liste se complète ou se remplace par un import)
  for c in select * from (values
    ('Grenache noir','Noir'),('Syrah','Noir'),('Mourvèdre','Noir'),('Carignan noir','Noir'),('Cinsault','Noir'),
    ('Lladoner pelut','Noir'),('Merlot','Noir'),('Cabernet sauvignon','Noir'),('Cabernet franc','Noir'),('Pinot noir','Noir'),
    ('Gamay','Noir'),('Malbec','Noir'),('Marselan','Noir'),('Tannat','Noir'),('Petit verdot','Noir'),
    ('Alicante Henri Bouschet','Noir'),('Caladoc','Noir'),('Muscat de Hambourg','Noir'),('Négrette','Noir'),('Fer servadou','Noir'),
    ('Mondeuse','Noir'),('Poulsard','Noir'),('Trousseau','Noir'),('Nielluccio','Noir'),('Sciaccarellu','Noir'),
    ('Chardonnay','Blanc'),('Sauvignon blanc','Blanc'),('Chenin blanc','Blanc'),('Viognier','Blanc'),('Roussanne','Blanc'),
    ('Marsanne','Blanc'),('Grenache blanc','Blanc'),('Macabeu','Blanc'),('Muscat à petits grains blancs','Blanc'),('Muscat d''Alexandrie','Blanc'),
    ('Vermentino','Blanc'),('Clairette','Blanc'),('Bourboulenc','Blanc'),('Piquepoul blanc','Blanc'),('Ugni blanc','Blanc'),
    ('Colombard','Blanc'),('Sémillon','Blanc'),('Muscadelle','Blanc'),('Riesling','Blanc'),('Gewurztraminer','Rose'),
    ('Pinot blanc','Blanc'),('Melon','Blanc'),('Aligoté','Blanc'),('Gros manseng','Blanc'),('Petit manseng','Blanc'),
    ('Savagnin','Blanc'),('Mauzac','Blanc'),('Tourbat','Blanc'),('Grenache gris','Gris'),('Pinot gris','Gris'),
    ('Sauvignon gris','Gris'),('Carignan blanc','Blanc'),('Carignan gris','Gris'),('Muscat à petits grains rouges','Rose')
  ) as v(nom, couleur) loop
    insert into bases_lignes (espace_id, onglet_id, valeurs)
    values (p_espace, v_cep, jsonb_build_object(v_nom::text, c.nom, v_coul::text, c.couleur));
  end loop;
end;
$$;
revoke all on function public._installer_base_viticole(uuid) from public, anon, authenticated;

-- Le pack viticole installe aussi la base ; désactivé, il l'archive (rien n'est supprimé)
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
    perform _installer_base_viticole(p_espace);
  else
    update espaces set pack = null where id = p_espace;
    update fiches_types set archived_at = now(), par_defaut = false
     where espace_id = p_espace and origine = 'viticole' and deleted_at is null;
    if not exists (select 1 from fiches_types where espace_id = p_espace and cible = 'entreprise' and par_defaut and deleted_at is null) then
      update fiches_types set par_defaut = true
       where id = (select id from fiches_types where espace_id = p_espace and cible = 'entreprise'
                     and archived_at is null and deleted_at is null order by ordre limit 1);
    end if;
    update bases_onglets set archived_at = now() where espace_id = p_espace and origine is not null and deleted_at is null;
  end if;
end;
$$;
revoke all on function public.activer_pack(uuid, text, boolean) from public, anon;
grant execute on function public.activer_pack(uuid, text, boolean) to authenticated;

-- Espaces où le pack était déjà actif : base installée maintenant
do $$
declare
  e uuid;
begin
  for e in select id from espaces where pack = 'viticole' and deleted_at is null loop
    perform _installer_base_viticole(e);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------
-- 6. Import en masse dans un onglet (CSV) : une seule requête par paquet
-- ---------------------------------------------------------------------
create or replace function public.importer_lignes(p_onglet uuid, p_lignes jsonb)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_espace uuid;
  v_n integer;
begin
  select espace_id into v_espace from bases_onglets where id = p_onglet and deleted_at is null;
  if v_espace is null or not public.est_membre(v_espace) then
    raise exception 'Onglet introuvable';
  end if;
  insert into bases_lignes (espace_id, onglet_id, valeurs)
  select v_espace, p_onglet, x from jsonb_array_elements(p_lignes) x;
  get diagnostics v_n = row_count;
  insert into journal (espace_id, user_id, action, table_nom, ligne_id, details)
  values (v_espace, auth.uid(), 'import', 'bases_lignes', p_onglet::text, jsonb_build_object('lignes', v_n));
  return v_n;
end;
$$;
revoke all on function public.importer_lignes(uuid, jsonb) from public, anon;
grant execute on function public.importer_lignes(uuid, jsonb) to authenticated;
