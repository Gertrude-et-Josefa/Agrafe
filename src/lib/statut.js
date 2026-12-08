/**
 * Statut lisible d'un temps.
 * Facturable ou non ; si facturable : facturé ou non, payé ou non (indépendants).
 * @param {{ facturable: boolean, facture: boolean, paye: boolean }} t
 */
export function libelleStatut(t) {
	if (!t.facturable) return 'Non facturable';
	if (t.facture && t.paye) return 'Facturé, payé';
	if (t.facture) return 'Facturé, non payé';
	if (t.paye) return 'Payé, non facturé';
	return 'À facturer';
}
