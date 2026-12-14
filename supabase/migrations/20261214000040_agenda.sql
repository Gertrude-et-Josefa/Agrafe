-- Agenda Google : une chose à faire peut être mise à l'agenda de la personne qui la coche.
-- On garde l'identifiant de l'événement, le calendrier et la personne (seule à pouvoir écrire dans son calendrier).
-- Aucun jeton Google n'est stocké. Rejouable.

alter table public.choses_a_faire add column if not exists agenda_evenement text;
alter table public.choses_a_faire add column if not exists agenda_calendrier text;
alter table public.choses_a_faire add column if not exists agenda_par uuid references auth.users (id) on delete set null;

-- Cohérence : les trois champs vont ensemble, et seule la personne elle-même s'inscrit comme propriétaire
create or replace function public._coherence_agenda_chose()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if (new.agenda_evenement is null) <> (new.agenda_calendrier is null) or (new.agenda_evenement is null) <> (new.agenda_par is null) then
    raise exception 'Agenda incomplet';
  end if;
  if new.agenda_par is distinct from old.agenda_par and new.agenda_par is not null
     and current_user = 'authenticated' and new.agenda_par <> auth.uid() then
    raise exception 'Agenda d''une autre personne';
  end if;
  return new;
end $$;

drop trigger if exists coherence_agenda on public.choses_a_faire;
create trigger coherence_agenda before update of agenda_evenement, agenda_calendrier, agenda_par on public.choses_a_faire
  for each row execute function public._coherence_agenda_chose();
