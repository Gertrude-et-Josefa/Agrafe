/**
 * État de l'enregistrement : chaque écriture vers la base (ajout, modification,
 * suppression) passe par ici, pour afficher « en cours », « enregistré » ou une erreur.
 */
export const enregistrement = $state({
	/** nombre d'écritures en cours */
	enCours: 0,
	/** la dernière écriture a-t-elle échoué ? */
	erreur: false
});

/** @type {typeof fetch} */
export async function fetchSuivi(entree, options) {
	const methode = (options?.method ?? (entree instanceof Request ? entree.method : 'GET')).toUpperCase();
	const adresse = typeof entree === 'string' ? entree : entree instanceof URL ? entree.href : entree.url;
	const ecriture = !['GET', 'HEAD', 'OPTIONS'].includes(methode) && !adresse.includes('/auth/v1/');
	if (!ecriture) return fetch(entree, options);
	enregistrement.enCours++;
	try {
		const reponse = await fetch(entree, options);
		enregistrement.erreur = !reponse.ok;
		return reponse;
	} catch (e) {
		enregistrement.erreur = true;
		throw e;
	} finally {
		enregistrement.enCours--;
	}
}
