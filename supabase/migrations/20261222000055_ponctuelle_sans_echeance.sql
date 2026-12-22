-- =====================================================================
-- Agrafe : migration 55
-- Tâche ponctuelle assignée sans échéance : la date n'est plus demandée.
-- premiere_echeance devient facultative (ponctuelles seulement), assigner_tache
-- ne la force plus à aujourd'hui pour une ponctuelle, generer_taches crée une
-- seule tâche sans échéance. Les tâches spéciales gardent une date. Rejouable.
-- =====================================================================

alter table public.taches_assignees alter column premiere_echeance drop not null;

create or replace function public.assigner_tache(p_catalogue uuid, p_entreprise uuid, p_premiere date, p_fin date default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ent entreprises%rowtype;
  v_recurrente boolean;
  v_id uuid;
begin
  select * into v_ent from entreprises where id = p_entreprise and deleted_at is null;
  if not found or not public.est_membre(v_ent.espace_id) then
    raise exception 'Entreprise introuvable';
  end if;
  select coalesce(recurrente, false) or special is not null into v_recurrente from taches_catalogue where id = p_catalogue and espace_id = v_ent.espace_id;
  insert into taches_assignees (espace_id, catalogue_id, client_id, entreprise_id, premiere_echeance, fin_le)
  values (v_ent.espace_id, p_catalogue, v_ent.client_id, v_ent.id,
          case when v_recurrente then coalesce(p_premiere, current_date) else p_premiere end, p_fin)
  returning id into v_id;
  perform generer_taches(v_ent.espace_id);
  return v_id;
end;
$$;
revoke all on function public.assigner_tache(uuid, uuid, date, date) from public, anon;
grant execute on function public.assigner_tache(uuid, uuid, date, date) to authenticated;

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
    select ta.*, c.nom, c.recurrente, c.frequence, c.intervalle, c.fin_type, c.fin_date, c.fin_nombre, c.jour_mois, c.mois_annee, c.mois_exclus
      from taches_assignees ta
      join taches_catalogue c on c.id = ta.catalogue_id
     where ta.espace_id = p_espace and ta.deleted_at is null
       and c.deleted_at is null and c.archived_at is null
       and c.special is null   -- les tâches spéciales ont leur propre génération
  loop
    if not a.recurrente and a.premiere_echeance is null then
      -- ponctuelle sans échéance : une seule tâche, jamais recréée (même mise à la corbeille)
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      select p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, null, v_statut
       where not exists (select 1 from taches t where t.assignation_id = a.id);
      continue;
    end if;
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
      exit when a.fin_le is not null and v_date > a.fin_le;   -- fin propre à cette entreprise
      exit when a.fin_type = 'nombre' and a.fin_nombre is not null and v_compte >= a.fin_nombre;
      if a.frequence = 'mois' and extract(month from v_date)::smallint = any (a.mois_exclus) then
        -- mois exclu : l'échéance déjà prévue et pas commencée part à la corbeille
        update taches set deleted_at = now()
         where assignation_id = a.id and echeance = v_date and deleted_at is null
           and fait_le is null and statut_id is not distinct from v_statut
           and not exists (select 1 from temps where temps.tache_id = taches.id and temps.deleted_at is null);
        continue;
      end if;
      v_compte := v_compte + 1;
      insert into taches (espace_id, catalogue_id, assignation_id, client_id, entreprise_id, nom, echeance, statut_id)
      values (p_espace, a.catalogue_id, a.id, a.client_id, a.entreprise_id, a.nom, v_date, v_statut)
      on conflict (assignation_id, echeance) where assignation_id is not null
      do update set deleted_at = null, replanifiee = false, nom = excluded.nom, statut_id = excluded.statut_id
        where taches.replanifiee;
      if found then n := n + 1; end if;
    end loop;
  end loop;
  return n + generer_speciales(p_espace);
end;
$$;
