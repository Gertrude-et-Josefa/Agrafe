-- =====================================================================
-- Agrafe : migration 17
-- Tâches annuelles : échéance « tous les ans le JJ/MM » (jour et mois
-- choisis dans le catalogue). Rejouable, uniquement des ajouts.
-- =====================================================================

alter table public.taches_catalogue add column if not exists mois_annee smallint check (mois_annee between 1 and 12);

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
    select ta.*, c.nom, c.recurrente, c.frequence, c.intervalle, c.fin_type, c.fin_date, c.fin_nombre, c.jour_mois, c.mois_annee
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
      if a.frequence = 'annee' and a.mois_annee is not null then
        -- « tous les ans le JJ/MM »
        v_base := make_date(extract(year from v_base)::int, a.mois_annee::int, 1);
      end if;
      if a.jour_mois is not null and a.frequence in ('mois', 'annee') then
        v_date := make_date(extract(year from v_base)::int, extract(month from v_base)::int,
                    least(a.jour_mois::int, extract(day from (date_trunc('month', v_base) + interval '1 month - 1 day'))::int));
      elsif a.frequence = 'annee' and a.mois_annee is not null then
        v_date := v_base;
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

create or replace function public.replanifier_catalogue()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (new.recurrente, new.frequence, new.intervalle, new.fin_type, new.fin_date, new.fin_nombre, new.jour_mois, new.mois_annee)
     is distinct from
     (old.recurrente, old.frequence, old.intervalle, old.fin_type, old.fin_date, old.fin_nombre, old.jour_mois, old.mois_annee)
     or new.nom is distinct from old.nom then
    perform _replanifier(array(select id from taches_assignees where catalogue_id = new.id and deleted_at is null));
  end if;
  return new;
end;
$$;
