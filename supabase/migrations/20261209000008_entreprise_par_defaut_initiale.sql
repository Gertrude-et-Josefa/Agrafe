-- Agrafe : par défaut, l'entreprise par défaut d'un client est sa première entreprise créée.
update public.clients c
set entreprise_defaut_id = (
  select e.id from public.entreprises e
  where e.client_id = c.id and e.deleted_at is null and e.archived_at is null
  order by e.created_at, e.id
  limit 1
)
where c.entreprise_defaut_id is null;
