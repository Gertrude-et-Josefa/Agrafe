-- Agrafe : la pause du chrono est gardée sur le serveur, pour la retrouver sur tous les appareils.
-- Le temps mis en pause est enregistré (fin renseignée) et marqué en_pause.
alter table public.temps add column if not exists en_pause boolean not null default false;

alter table public.temps drop constraint if exists en_pause_si_fini;
alter table public.temps add constraint en_pause_si_fini check (not en_pause or fin is not null);

-- Une seule pause à la fois par personne
create unique index if not exists temps_une_pause on public.temps (user_id) where en_pause and deleted_at is null;

-- Démarrer un chrono met fin à la pause éventuelle
create or replace function public.demarrer_chrono(
  p_espace uuid,
  p_client uuid default null,
  p_projet uuid default null,
  p_note text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_id uuid;
begin
  if not public.est_membre(p_espace) then
    raise exception 'Accès refusé';
  end if;

  update public.temps
     set en_pause = false
   where user_id = auth.uid() and en_pause;

  update public.temps
     set fin = now()
   where user_id = auth.uid() and fin is null and deleted_at is null;

  insert into public.temps (espace_id, client_id, projet_id, note)
  values (p_espace, p_client, p_projet, p_note)
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.demarrer_chrono(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.demarrer_chrono(uuid, uuid, uuid, text) to authenticated;
