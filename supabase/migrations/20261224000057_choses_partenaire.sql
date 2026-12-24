-- =====================================================================
-- Agrafe : migration 57
-- Une chose à faire peut être liée à un partenaire (une personne du réseau
-- ou un organisme) plutôt qu'à un client. Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.choses_a_faire add column if not exists contact_id uuid references public.contacts (id) on delete set null;
alter table public.choses_a_faire add column if not exists organisme_id uuid references public.organismes (id) on delete set null;

create or replace function public.verifier_partenaire_chose()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.contact_id is not null and not exists (select 1 from contacts where id = new.contact_id and espace_id = new.espace_id) then
    raise exception 'Partenaire inconnu dans cet espace';
  end if;
  if new.organisme_id is not null and not exists (select 1 from organismes where id = new.organisme_id and espace_id = new.espace_id) then
    raise exception 'Organisme inconnu dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists partenaire_coherent on public.choses_a_faire;
create trigger partenaire_coherent before insert or update of contact_id, organisme_id on public.choses_a_faire
  for each row execute function public.verifier_partenaire_chose();

-- Logo d'un organisme (image rangée dans le stockage « fichiers »)
alter table public.organismes add column if not exists logo_chemin text;
