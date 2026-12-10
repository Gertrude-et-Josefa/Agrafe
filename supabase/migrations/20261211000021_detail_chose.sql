-- =====================================================================
-- Agrafe : migration 21
-- Une chose à faire reçoit une note et des fichiers.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.choses_a_faire add column if not exists note text;
alter table public.fichiers add column if not exists chose_id uuid references public.choses_a_faire (id) on delete set null;
create index if not exists fichiers_par_chose on public.fichiers (chose_id) where deleted_at is null;

create or replace function public.verifier_coherence_fichier_chose()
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
drop trigger if exists coherence_chose on public.fichiers;
create trigger coherence_chose before insert or update of chose_id on public.fichiers
  for each row execute function public.verifier_coherence_fichier_chose();
