-- =====================================================================
-- Agrafe : migration 26
-- Fiche client : un rôle (ex. « fils », « gérant »), à côté du nom.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.clients add column if not exists role text;
