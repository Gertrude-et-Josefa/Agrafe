-- Agrafe : un temps facturable peut être payé sans avoir été facturé
-- (acompte, règlement direct). « Facturé » et « Payé » deviennent deux
-- sous-statuts indépendants de « Facturable ».

alter table public.temps drop constraint if exists paye_si_facture;
alter table public.temps add constraint paye_si_facturable check (not paye or facturable);
