import { VERSION } from '#lib/version.js';

/**
 * Mises à jour de l'application : on compare version.json (publié avec chaque mise en ligne)
 * au numéro de la version ouverte.
 */
export const miseAJour = $state({
	/** 'inconnu' | 'verification' | 'a-jour' | 'disponible' | 'erreur' */
	etat: 'inconnu',
	/** numéro publié, s'il diffère */
	/** @type {string | null} */ disponible: null,
	/** « Plus tard » : la fenêtre ne revient pas avant le prochain lancement */
	reportee: false,
	enCours: false
});

/** @param {boolean} [discret] en arrière-plan : rien ne s'affiche en cas d'erreur réseau */
export async function verifierMiseAJour(discret = true) {
	if (!discret) miseAJour.etat = 'verification';
	try {
		const r = await fetch(`/version.json?t=${Date.now()}`, { cache: 'no-store' });
		if (!r.ok) throw new Error(String(r.status));
		const { version } = await r.json();
		miseAJour.disponible = version && version !== VERSION ? version : null;
		// Déjà rechargé pour cette version sans l'obtenir (mise en ligne pas finie) : on ne réaffiche pas la fenêtre
		try {
			if (miseAJour.disponible && sessionStorage.getItem('agrafe.majTentee') === version) miseAJour.reportee = true;
		} catch {
			// stockage indisponible
		}
		miseAJour.etat = miseAJour.disponible ? 'disponible' : 'a-jour';
	} catch {
		if (!discret) miseAJour.etat = 'erreur';
	}
}

let demarre = false;
/** Vérifie au démarrage, au retour au premier plan, puis toutes les 10 minutes si l'app est visible. */
export function surveillerMisesAJour() {
	if (demarre) return;
	demarre = true;
	verifierMiseAJour();
	document.addEventListener('visibilitychange', () => {
		if (document.visibilityState === 'visible') verifierMiseAJour();
	});
	setInterval(() => {
		if (document.visibilityState === 'visible') verifierMiseAJour();
	}, 10 * 60_000);
}

/** Mise à jour forcée : fichiers rechargés, caches vidés, service worker mis à jour, page rechargée. */
export async function installerMiseAJour() {
	miseAJour.enCours = true;
	try {
		if (miseAJour.disponible) sessionStorage.setItem('agrafe.majTentee', miseAJour.disponible);
	} catch {
		// stockage indisponible
	}
	try {
		await Promise.all(['./', 'index.html', 'version.json', 'sw.js'].map((f) => fetch('/' + f.replace('./', ''), { cache: 'reload' }).catch(() => {})));
		if ('caches' in window) await Promise.all((await caches.keys()).map((c) => caches.delete(c)));
		const enregistrements = (await navigator.serviceWorker?.getRegistrations()) ?? [];
		await Promise.all(enregistrements.map((e) => e.update().catch(() => {})));
	} catch {
		// on recharge quand même
	}
	location.replace(`${location.pathname}?v=${Date.now()}`);
}
