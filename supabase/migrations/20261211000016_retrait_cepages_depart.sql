-- =====================================================================
-- Agrafe : migration 16
-- La première version de la migration 13 installait une liste de cépages
-- de départ avec le pack viticole. Décision du 10 décembre : la base
-- part vide. Les cépages de départ sont mis à la corbeille (rien n'est
-- effacé, chaque retrait est inscrit au journal).
-- Seules les lignes créées en même temps que l'onglet sont visées :
-- celles ajoutées ou importées ensuite ne sont pas touchées.
-- Rejouable, sans effet si la base n'a jamais reçu ces cépages.
-- =====================================================================

update public.bases_lignes l
   set deleted_at = now()
  from public.bases_onglets o
 where l.onglet_id = o.id
   and o.origine = 'cepages'
   and l.deleted_at is null
   and l.created_at = o.created_at;
