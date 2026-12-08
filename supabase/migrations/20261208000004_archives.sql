-- Agrafe : archiver (masqué, réversible à tout moment) n'est plus supprimer (corbeille 30 jours).
alter table public.clients    add column if not exists archived_at timestamptz;
alter table public.projets    add column if not exists archived_at timestamptz;
alter table public.etiquettes add column if not exists archived_at timestamptz;

-- Jusqu'ici, le bouton « Archiver » remplissait deleted_at : on les range dans les archives.
update public.clients    set archived_at = deleted_at, deleted_at = null where deleted_at is not null;
update public.projets    set archived_at = deleted_at, deleted_at = null where deleted_at is not null;
update public.etiquettes set archived_at = deleted_at, deleted_at = null where deleted_at is not null;
