-- =====================================================================
-- Agrafe : migration 23
-- Les choses à faire ont un statut, comme les tâches (même liste :
-- À faire, En cours, En attente…). « Faite » reste la date fait_le.
-- Un chrono lancé depuis une chose à faire la passe « En cours ».
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.choses_a_faire add column if not exists statut_id uuid references public.statuts_taches (id) on delete set null;

create or replace function public.verifier_statut_chose()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.statut_id is not null and not exists (select 1 from statuts_taches where id = new.statut_id and espace_id = new.espace_id) then
    raise exception 'Statut inconnu dans cet espace';
  end if;
  return new;
end;
$$;
drop trigger if exists coherence_statut on public.choses_a_faire;
create trigger coherence_statut before insert or update of statut_id on public.choses_a_faire
  for each row execute function public.verifier_statut_chose();

create or replace function public.demarrer_chrono_lie(
  p_espace uuid, p_client uuid, p_note text,
  p_entreprise uuid default null, p_tache uuid default null, p_chose uuid default null)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_id uuid;
begin
  v_id := public.demarrer_chrono(p_espace, p_client, null, p_note);
  update temps
     set entreprise_id = coalesce(p_entreprise, entreprise_id),
         tache_id = coalesce(p_tache, tache_id),
         chose_id = coalesce(p_chose, chose_id)
   where id = v_id;
  if p_chose is not null then
    update choses_a_faire
       set statut_id = (select id from statuts_taches where espace_id = p_espace and cle = 'en_cours' and deleted_at is null limit 1)
     where id = p_chose and fait_le is null;
  end if;
  return v_id;
end;
$$;
revoke all on function public.demarrer_chrono_lie(uuid, uuid, text, uuid, uuid, uuid) from public, anon;
grant execute on function public.demarrer_chrono_lie(uuid, uuid, text, uuid, uuid, uuid) to authenticated;
