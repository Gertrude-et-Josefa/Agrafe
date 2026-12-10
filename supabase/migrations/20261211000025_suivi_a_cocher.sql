-- =====================================================================
-- Agrafe : migration 25
-- Suivi : une ligne « [] » rattachée à une tâche devient une case à cocher
-- de la tâche ; le reste du texte reste une note de la tâche.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.suivi add column if not exists a_cocher boolean not null default false;
