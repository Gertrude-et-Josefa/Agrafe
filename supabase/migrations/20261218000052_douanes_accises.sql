-- =====================================================================
-- Agrafe : migration 52
-- Onglet Douanes : plusieurs n° d'accise par entreprise, chacun avec ses sous-entrepôts.
--   * entrepots.type : 'accise' (n° d'accise, cadre) ou 'sous_entrepot' (rattaché à un n° d'accise)
--   * entrepots.principal : le cadre du n° d'accise de la fiche (son numéro reste dans la fiche)
--   * entrepots.libelle : ce que c'est ; habilitations : à venir (liste de produits autorisés)
-- Les sous-entrepôts déjà saisis sont rattachés au n° d'accise principal. Rejouable.
-- =====================================================================

alter table public.entrepots add column if not exists type text not null default 'sous_entrepot';
alter table public.entrepots add column if not exists parent_id uuid references public.entrepots (id);
alter table public.entrepots add column if not exists principal boolean not null default false;
alter table public.entrepots add column if not exists libelle text;
alter table public.entrepots add column if not exists habilitations text[] not null default '{}';

alter table public.entrepots drop constraint if exists entrepots_type;
alter table public.entrepots add constraint entrepots_type check (type in ('accise', 'sous_entrepot'));
alter table public.entrepots drop constraint if exists entrepots_principal_accise;
alter table public.entrepots add constraint entrepots_principal_accise check (not principal or type = 'accise');
create unique index if not exists entrepots_un_principal on public.entrepots (entreprise_id) where principal and deleted_at is null;

-- Cohérence : entreprise du même espace ; un sous-entrepôt dépend d'un n° d'accise de la même entreprise ;
-- un n° d'accise ne dépend de rien
create or replace function public.verifier_coherence_entrepot()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from entreprises where id = new.entreprise_id and espace_id = new.espace_id) then
    raise exception 'Entreprise inconnue dans cet espace';
  end if;
  if new.type = 'accise' and new.parent_id is not null then
    raise exception 'Un n° d''accise ne dépend pas d''un autre';
  end if;
  if new.parent_id is not null and not exists (
    select 1 from entrepots where id = new.parent_id and entreprise_id = new.entreprise_id and type = 'accise'
  ) then
    raise exception 'Sous-entrepôt rattaché à un n° d''accise inconnu';
  end if;
  return new;
end;
$$;

-- Sous-entrepôts déjà saisis : un cadre principal par entreprise, puis rattachement
insert into public.entrepots (espace_id, entreprise_id, type, principal, ordre)
select distinct e.espace_id, e.entreprise_id, 'accise', true, 0
from public.entrepots e
where e.type = 'sous_entrepot' and e.parent_id is null and e.deleted_at is null
  and not exists (select 1 from public.entrepots p where p.entreprise_id = e.entreprise_id and p.principal and p.deleted_at is null);

update public.entrepots s set parent_id = p.id
from public.entrepots p
where s.type = 'sous_entrepot' and s.parent_id is null and s.deleted_at is null
  and p.entreprise_id = s.entreprise_id and p.principal and p.deleted_at is null;
