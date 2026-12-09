-- Agrafe : entreprise par défaut d'un client, proposée d'office sur ses temps.
-- Et nettoyage des entreprises en double (même nom pour un même client).

-- 1. Doublons : on garde la plus ancienne, les temps y sont rattachés, les autres vont à la corbeille
with doublons as (
  select id, first_value(id) over (partition by client_id, lower(trim(nom)) order by created_at, id) as gardee
  from public.entreprises
  where deleted_at is null
)
update public.temps t set entreprise_id = d.gardee
from doublons d
where t.entreprise_id = d.id and d.id <> d.gardee;

with doublons as (
  select id, first_value(id) over (partition by client_id, lower(trim(nom)) order by created_at, id) as gardee
  from public.entreprises
  where deleted_at is null
)
update public.entreprises e set deleted_at = now()
from doublons d
where e.id = d.id and d.id <> d.gardee;

-- 2. Plus jamais deux entreprises du même nom pour un client
create unique index if not exists entreprises_nom_unique
  on public.entreprises (client_id, lower(trim(nom))) where deleted_at is null;

alter table public.clients
  add column if not exists entreprise_defaut_id uuid references public.entreprises (id) on delete set null;

-- L'entreprise par défaut doit appartenir au client
create or replace function public.verifier_entreprise_defaut()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.entreprise_defaut_id is not null and not exists (
    select 1 from public.entreprises where id = new.entreprise_defaut_id and client_id = new.id
  ) then
    raise exception 'Entreprise inconnue pour ce client';
  end if;
  return new;
end;
$$;

drop trigger if exists entreprise_defaut on public.clients;
create trigger entreprise_defaut before update of entreprise_defaut_id on public.clients
  for each row execute function public.verifier_entreprise_defaut();
