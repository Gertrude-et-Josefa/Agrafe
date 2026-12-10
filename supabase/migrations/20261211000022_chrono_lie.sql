-- =====================================================================
-- Agrafe : migration 22
-- Démarrer un chrono déjà rattaché à une entreprise, une tâche ou une
-- chose à faire, en une seule opération (plus de chrono démarré sans
-- son lien si la seconde étape échoue). Rejouable.
-- =====================================================================

create or replace function public.demarrer_chrono_lie(
  p_espace uuid, p_client uuid, p_note text,
  p_entreprise uuid default null, p_tache uuid default null, p_chose uuid default null)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_id uuid;
begin
  v_id := public.demarrer_chrono(p_espace, p_client, null, p_note);
  update temps
     set entreprise_id = coalesce(p_entreprise, entreprise_id),
         tache_id = coalesce(p_tache, tache_id),
         chose_id = coalesce(p_chose, chose_id)
   where id = v_id;
  return v_id;
end;
$$;
revoke all on function public.demarrer_chrono_lie(uuid, uuid, text, uuid, uuid, uuid) from public, anon;
grant execute on function public.demarrer_chrono_lie(uuid, uuid, text, uuid, uuid, uuid) to authenticated;
