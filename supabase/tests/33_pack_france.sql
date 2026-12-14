\set ON_ERROR_STOP 1
do $$
begin
  if (select vignobles from packs where code = '66') <> '{Roussillon,Languedoc-Roussillon}' then raise exception 'F1 pack 66'; end if;
  if (select vignobles from packs where code = 'France') <> '{Vin de France}' then raise exception 'F2 pack France'; end if;
  if (select count(*) from packs) <> 2 then raise exception 'F3 nombre de packs'; end if;
  raise notice 'F1-F3 ok';
end $$;
