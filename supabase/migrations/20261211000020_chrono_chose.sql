-- =====================================================================
-- Agrafe : migration 20
-- Un temps peut être rattaché à une chose à faire (chrono lancé depuis
-- l'Accueil). Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.temps add column if not exists chose_id uuid references public.choses_a_faire (id) on delete set null;
create index if not exists temps_par_chose on public.temps (chose_id) where deleted_at is null;

create or replace function public.verifier_coherence_temps_chose()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.chose_id is not null and not exists (select 1 from choses_a_faire where id = new.chose_id and espace_id = new.espace_id) then
    raise exception 'Chose à faire inconnue dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence_chose on public.temps;
create trigger coherence_chose before insert or update of chose_id on public.temps
  for each row execute function public.verifier_coherence_temps_chose();
