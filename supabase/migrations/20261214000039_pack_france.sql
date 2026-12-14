-- Packs : le pack 66 regroupe les vins du Roussillon et l'IGP Pays d'Oc ; les Vins de France ont leur propre pack.
-- Définition des packs seulement, aucune donnée de référentiel. Rejouable.

insert into public.packs (code, nom, vignobles)
values ('66', 'Roussillon', '{Roussillon,Languedoc-Roussillon}'),
       ('France', 'Vins de France', '{Vin de France}')
on conflict (code) do update set nom = excluded.nom, vignobles = excluded.vignobles;
