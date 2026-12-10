-- =====================================================================
-- Agrafe : migration 14
--   1. Jour de l'échéance dans le catalogue (« le 10 du mois »)
--   2. Changer la règle d'une tâche récurrente replanifie seulement les
--      occurrences à venir et pas commencées (cahier des charges, 9 décembre).
-- Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.taches_catalogue add column if not exists jour_mois smallint check (jour_mois between 1 and 31);
-- Occurrence retirée par une replanification (et non annulée par l'utilisateur) :
-- elle peut revenir si la nouvelle règle retombe sur la même date.
alter table public.taches add column if not exists replanifiee boolean not null default false;

-- ---------------------------------------------------------------------
-- Génération sur 12 mois glissants, avec le jour du mois
-- ---------------------------------------------------------------------
create or replace function public.generer_taches(p_espace uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  a record;
  v_pas interval;
  v_base date;
  v_date date;
  v_limite date := current_date + interval '12 months';
  v_statut uuid;
  k int;
  v_compte int;
  n int := 0;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;
  perform installer_statuts(p_espace);
  select id into v_statut from statuts_taches where espace_id = p_espace and cle = 'a_faire' and deleted_at is null;

  for a in
    select ta.*, c.nom, c.recurrente, c.frequence, c.intervalle, c.fin_type, c.fin_date, c.fin_nombre, c.jour_mois
      from taches_assignees ta
      join taches_catalogue c on c.id = ta.catalogue_id
     where ta.espace_id = p_espace and ta.deleted_at is null
       and c.deleted_at is null and c.archived_at is null
  loop
    if not a.recurrente then
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, a.premiere_echeance, v_statut)
      on conflict (assignation_id, echeance) where assignation_id is not null
      do update set deleted_at = null, replanifiee = false, nom = excluded.nom
        where taches.replanifiee;
      continue;
    end if;
    v_pas := case a.frequence when 'jour' then interval '1 day' when 'semaine' then interval '7 days'
                              when 'mois' then interval '1 month' else interval '1 year' end;
    k := 0;
    v_compte := 0;
    loop
      v_base := (a.premiere_echeance + (v_pas * (k * a.intervalle)))::date;
      v_date := v_base;
      -- « le N du mois » : ramené au dernier jour pour les mois plus courts
      if a.jour_mois is not null and a.frequence in ('mois', 'annee') then
        v_date := make_date(extract(year from v_base)::int, extract(month from v_base)::int,
                    least(a.jour_mois::int, extract(day from (date_trunc('month', v_base) + interval '1 month - 1 day'))::int));
      end if;
      k := k + 1;
      exit when k > 1000;
      continue when v_date < a.premiere_echeance;   -- jamais avant la première échéance choisie
      exit when v_date > v_limite;
      exit when a.fin_type = 'date' and a.fin_date is not null and v_date > a.fin_date;
      exit when a.fin_type = 'nombre' and a.fin_nombre is not null and v_compte >= a.fin_nombre;
      v_compte := v_compte + 1;
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, v_date, v_statut)
      on conflict (assignation_id, echeance) where assignation_id is not null
      do update set deleted_at = null, replanifiee = false, nom = excluded.nom, statut_id = excluded.statut_id
        where taches.replanifiee;
      if found then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end;
$$;
revoke all on function public.generer_taches(uuid) from public, anon;
grant execute on function public.generer_taches(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- Replanification : seules les occurrences à venir, « À faire », sans
-- temps ni note ni justificatif, sont retirées puis recalculées.
-- ---------------------------------------------------------------------
create or replace function public._replanifier(p_assignations uuid[])
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_espace uuid;
begin
  update taches t set deleted_at = now(), replanifiee = true
   where t.assignation_id = any (p_assignations)
     and t.deleted_at is null and t.fait_le is null and not t.provisoire and not t.demande_client
     and t.echeance >= current_date
     and t.statut_id in (select id from statuts_taches where cle = 'a_faire')
     and not exists (select 1 from temps x where x.tache_id = t.id and x.deleted_at is null)
     and not exists (select 1 from suivi s where s.tache_id = t.id and s.deleted_at is null)
     and not exists (select 1 from fichiers f where f.tache_id = t.id and f.deleted_at is null);
  for v_espace in select distinct espace_id from taches_assignees where id = any (p_assignations) loop
    perform generer_taches(v_espace);
  end loop;
end;
$$;
revoke all on function public._replanifier(uuid[]) from public, anon, authenticated;

create or replace function public.replanifier_catalogue()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (new.recurrente, new.frequence, new.intervalle, new.fin_type, new.fin_date, new.fin_nombre, new.jour_mois)
     is distinct from
     (old.recurrente, old.frequence, old.intervalle, old.fin_type, old.fin_date, old.fin_nombre, old.jour_mois)
     or new.nom is distinct from old.nom then
    perform _replanifier(array(select id from taches_assignees where catalogue_id = new.id and deleted_at is null));
  end if;
  return new;
end;
$$;
drop trigger if exists replanifier on public.taches_catalogue;
create trigger replanifier after update on public.taches_catalogue
  for each row execute function public.replanifier_catalogue();

create or replace function public.replanifier_assignation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.premiere_echeance is distinct from old.premiere_echeance and new.deleted_at is null then
    perform _replanifier(array[new.id]);
  end if;
  return new;
end;
$$;
drop trigger if exists replanifier on public.taches_assignees;
create trigger replanifier after update of premiere_echeance on public.taches_assignees
  for each row execute function public.replanifier_assignation();
