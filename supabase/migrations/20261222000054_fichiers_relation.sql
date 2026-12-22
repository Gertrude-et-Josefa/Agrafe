-- =====================================================================
-- Agrafe : migration 54
-- Onglet « Relations » : pièces jointes (PDF, devis, Word…) d'une note de relation.
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.fichiers add column if not exists relation_id uuid references public.notes_relation (id) on delete set null;
create index if not exists fichiers_par_relation on public.fichiers (relation_id) where deleted_at is null;

-- Cohérence : la note est dans le même espace
create or replace function public.verifier_coherence_fichier_relation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.relation_id is not null and not exists (select 1 from notes_relation where id = new.relation_id and espace_id = new.espace_id) then
    raise exception 'Note de relation inconnue dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence_relation on public.fichiers;
create trigger coherence_relation before insert or update of relation_id on public.fichiers
  for each row execute function public.verifier_coherence_fichier_relation();
