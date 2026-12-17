-- =====================================================================
-- Agrafe : migration 48
-- Un contact peut n'avoir qu'un prénom ou qu'un nom (au moins l'un des deux).
-- Rejouable.
-- =====================================================================

alter table public.contacts alter column nom drop not null;

-- L'ancienne règle « nom obligatoire » est remplacée par « prénom ou nom »
do $$
declare
  c record;
begin
  for c in
    select con.conname from pg_constraint con
    where con.conrelid = 'public.contacts'::regclass and con.contype = 'c'
      and pg_get_constraintdef(con.oid) ilike '%length(TRIM(BOTH FROM nom))%'
      and con.conname <> 'contacts_prenom_ou_nom'
  loop
    execute format('alter table public.contacts drop constraint %I', c.conname);
  end loop;
end;
$$;

alter table public.contacts drop constraint if exists contacts_prenom_ou_nom;
alter table public.contacts add constraint contacts_prenom_ou_nom
  check (length(trim(coalesce(nom, ''))) > 0 or length(trim(coalesce(prenom, ''))) > 0);
