-- Agrafe : demande de suppression de compte (effective 30 jours plus tard, annulable d'ici là).
alter table public.profils add column if not exists suppression_demandee_le timestamptz;
