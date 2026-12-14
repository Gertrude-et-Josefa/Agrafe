import { goto } from '$app/navigation';
import { chrono, arreter, terminerPause } from '#lib/chrono.svelte.js';
import { taches, libelleTache, estFaite, statutCle, changerStatut, marquerChose } from '#lib/taches.svelte.js';

/**
 * Arrêt du chrono, depuis la barre du chrono comme depuis une chose à faire.
 * Le chrono s'arrête toujours ; s'il venait d'une chose à faire ou d'une tâche pas encore faite,
 * Agrafe demande si elle est terminée : oui la coche, non la laisse en cours.
 */
export const arret = $state({
	/** @type {{ libelle: string, entreprise: string | null, fin?: Date, chose: any, tache: any } | null} */
	question: null
});

/** @param {Date} [fin] */
async function stopper(fin) {
	if (chrono.enCours) await arreter(fin);
	else await terminerPause();
}

/** Demande l'arrêt du chrono (en marche ou en pause). @param {Date} [fin] */
export async function demanderArret(fin) {
	const tacheId = chrono.enCours?.tache_id ?? chrono.pause?.tache_id;
	const choseId = chrono.enCours?.chose_id ?? chrono.pause?.chose_id;
	const c = choseId ? taches.choses.find((x) => x.id === choseId) : null;
	const t = tacheId ? taches.liste.find((x) => x.id === tacheId) : null;
	const faite = statutCle('faite');
	if (c && !c.fait_le) {
		arret.question = { libelle: c.titre, entreprise: c.entreprise_id, fin, chose: c, tache: null };
		return;
	}
	if (t && faite && !estFaite(t)) {
		arret.question = { libelle: libelleTache(t), entreprise: t.entreprise_id, fin, chose: null, tache: t };
		return;
	}
	await stopper(fin);
}

/** Réponse à « est terminée ? » : oui, non, ou annuler (le chrono continue). @param {'oui' | 'non' | 'annuler'} r */
export async function repondreArret(r) {
	const q = arret.question;
	arret.question = null;
	if (!q || r === 'annuler') return;
	await stopper(q.fin);
	if (r !== 'oui') return; // non : la chose ou la tâche reste en cours
	if (q.chose) {
		await marquerChose(q.chose, true);
		return;
	}
	const faite = statutCle('faite');
	if (q.tache && faite) await changerStatut(q.tache, faite.id);
	// on ouvre la tâche pour y déposer les justificatifs
	taches.aOuvrir = { tache: q.tache.id };
	const ici = location.pathname;
	if (!(ici.startsWith('/accueil') || ici.startsWith('/taches'))) await goto('/accueil');
}
