-- =====================================================================
-- Agrafe : migration 27
-- Tâche : un complément de nom, affiché en plus petit à côté du nom.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.taches add column if not exists complement text;
