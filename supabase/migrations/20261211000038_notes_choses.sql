-- Notes datées d'une chose à faire (comme pour les tâches). Elles vont dans le suivi,
-- distinctes de la ligne « chose à faire » elle-même (chose_id). Rejouable, uniquement des ajouts.

alter table public.suivi add column if not exists chose_note_id uuid references public.choses_a_faire (id) on delete set null;
create index if not exists suivi_par_chose_note on public.suivi (chose_note_id) where deleted_at is null;

create or replace function public.verifier_coherence_suivi()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name = 'suivi' then
    if new.client_id is not null and not exists (select 1 from clients where id = new.client_id and espace_id = new.espace_id) then
      raise exception 'Client inconnu dans cet espace';
    end if;
    if new.entreprise_id is not null and not exists (
         select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id
           and (new.client_id is null or client_id = new.client_id)) then
      raise exception 'Entreprise inconnue pour ce client';
    end if;
    if new.tache_id is not null and not exists (select 1 from taches where id = new.tache_id and espace_id = new.espace_id) then
      raise exception 'Tâche inconnue dans cet espace';
    end if;
    if new.chose_id is not null and not exists (select 1 from choses_a_faire where id = new.chose_id and espace_id = new.espace_id) then
      raise exception 'Chose à faire inconnue dans cet espace';
    end if;
    if new.chose_note_id is not null and not exists (select 1 from choses_a_faire where id = new.chose_note_id and espace_id = new.espace_id) then
      raise exception 'Chose à faire inconnue dans cet espace';
    end if;
  elsif tg_table_name = 'fichiers' then
    if new.suivi_id is not null and not exists (select 1 from suivi where id = new.suivi_id and espace_id = new.espace_id) then
      raise exception 'Note inconnue dans cet espace';
    end if;
  end if;
  return new;
end;
$$;
