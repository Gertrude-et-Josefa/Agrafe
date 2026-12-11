import { supabase } from '#lib/supabase.js';

/**
 * Chrono en cours de l'utilisateur. L'heure de départ est sur le serveur :
 * fermer la page ou changer d'appareil ne l'arrête pas.
 */
export const chrono = $state({
	/** @type {any | null} */ enCours: null,
	/** @type {string[]} étiquettes cochées du chrono en cours */ etiquettes: [],
	maintenant: Date.now(),
	/** incrémenté à chaque enregistrement, pour rafraîchir les listes */
	version: 0,
	/** demande de placer le curseur dans la description (démarrage depuis le bouton +) */
	saisie: false,
	/** chrono arrêté automatiquement par le démarrage d'un nouveau (pour pouvoir annuler) */
	/** @type {{ id: string, nouveau: string, espaceId: string } | null} */ remplace: null,
	/** chrono interrompu, à proposer de reprendre quand on arrêtera celui qui l'a remplacé */
	/** @type {{ pour: string, espaceId: string, client_id: string | null, projet_id: string | null, entreprise_id?: string | null, note: string | null, etiquettes: string[] } | null} */
	interrompu: lireInterrompu(),
	/** proposition affichée : reprendre le chrono interrompu */
	/** @type {any | null} */ reprise: null,
	/** chrono en pause : ses informations, pour repartir à l'identique */
	/** @type {any | null} */ pause: lireStockage('agrafe.pause')
});

/** @param {string} cle */
function lireStockage(cle) {
	try {
		return JSON.parse(localStorage.getItem(cle) ?? 'null');
	} catch {
		return null;
	}
}
/** @param {any} v */
function garderPause(v) {
	chrono.pause = v;
	try {
		if (v) localStorage.setItem('agrafe.pause', JSON.stringify(v));
		else localStorage.removeItem('agrafe.pause');
	} catch {
		// stockage indisponible
	}
}

function lireInterrompu() {
	try {
		return JSON.parse(localStorage.getItem('agrafe.interrompu') ?? 'null');
	} catch {
		return null;
	}
}
/** @param {any} v */
function garderInterrompu(v) {
	chrono.interrompu = v;
	try {
		if (v) localStorage.setItem('agrafe.interrompu', JSON.stringify(v));
		else localStorage.removeItem('agrafe.interrompu');
	} catch {
		// stockage indisponible : la proposition ne survivra pas à un rechargement
	}
}

let minuteur = null;
function demarrerHorloge() {
	if (minuteur) return;
	minuteur = setInterval(() => (chrono.maintenant = Date.now()), 1000);
}

/** @param {string} espaceId */
export async function chargerChrono(espaceId) {
	const { data: utilisateur } = await supabase.auth.getUser();
	const { data, error } = await supabase
		.from('temps')
		.select('*')
		.eq('espace_id', espaceId)
		.eq('user_id', utilisateur.user?.id)
		.is('fin', null)
		.is('deleted_at', null)
		.maybeSingle();
	if (error) throw error;
	chrono.enCours = data;
	chrono.etiquettes = [];
	if (data) {
		const { data: et } = await supabase.from('temps_etiquettes').select('etiquette_id').eq('temps_id', data.id);
		chrono.etiquettes = (et ?? []).map((e) => e.etiquette_id);
	}
	await chargerPause(espaceId, utilisateur.user?.id);
	demarrerHorloge();
}

/** Lecture des champs à reprendre depuis un temps. @param {any} t @param {string[]} etiquettes */
function infosDe(t, etiquettes) {
	return {
		espaceId: t.espace_id,
		client_id: t.client_id ?? null,
		projet_id: t.projet_id ?? null,
		...('entreprise_id' in t ? { entreprise_id: t.entreprise_id ?? null } : {}),
		...(t.tache_id ? { tache_id: t.tache_id } : {}),
		...(t.chose_id ? { chose_id: t.chose_id } : {}),
		...(t.facturable === false ? { facturable: false } : {}),
		note: t.note ?? null,
		etiquettes
	};
}

/** La pause est gardée sur le serveur (temps marqué en_pause) : la même sur tous les appareils. @param {string} espaceId @param {string | undefined} userId */
async function chargerPause(espaceId, userId) {
	const { data, error } = await supabase
		.from('temps')
		.select('*, temps_etiquettes(etiquette_id)')
		.eq('espace_id', espaceId)
		.eq('user_id', userId)
		.eq('en_pause', true)
		.is('deleted_at', null)
		.maybeSingle();
	if (error) return; // base pas encore à jour : on garde la pause de cet appareil
	pauseServeur = true;
	garderPause(
		data
			? {
					...infosDe(data, (data.temps_etiquettes ?? []).map((/** @type {any} */ e) => e.etiquette_id)),
					id: data.id,
					depuis: data.fin
				}
			: null
	);
}
let pauseServeur = false;

/** @param {string} espaceId @param {{client_id?: string|null, projet_id?: string|null, note?: string|null, entreprise_id?: string|null, tache_id?: string|null, chose_id?: string|null}} [valeurs] */
export async function demarrer(espaceId, valeurs = {}) {
	const precedent = chrono.enCours?.id ?? null;
	if (chrono.pause && valeurs !== chrono.reprise) garderPause(null);
	const avant = chrono.enCours
		? {
				espaceId,
				client_id: chrono.enCours.client_id ?? null,
				projet_id: chrono.enCours.projet_id ?? null,
				...('entreprise_id' in chrono.enCours ? { entreprise_id: chrono.enCours.entreprise_id ?? null } : {}),
				note: chrono.enCours.note ?? null,
				etiquettes: [...chrono.etiquettes]
			}
		: null;
	// Chrono lancé depuis une tâche ou une chose à faire : démarré déjà rattaché (migration 22)
	const lie = valeurs.entreprise_id || valeurs.tache_id || valeurs.chose_id;
	/** @type {Record<string, any> | null} */
	let restant = null;
	if (lie) {
		const { error } = await supabase.rpc('demarrer_chrono_lie', {
			p_espace: espaceId,
			p_client: valeurs.client_id ?? null,
			p_note: valeurs.note ?? null,
			p_entreprise: valeurs.entreprise_id ?? null,
			p_tache: valeurs.tache_id ?? null,
			p_chose: valeurs.chose_id ?? null
		});
		if (error && !/demarrer_chrono_lie|PGRST202/.test(`${error.code} ${error.message}`)) throw error;
		if (error) restant = Object.fromEntries(['entreprise_id', 'tache_id', 'chose_id'].filter((k) => valeurs[k]).map((k) => [k, valeurs[k]]));
	}
	if (!lie || restant) {
		const { error } = await supabase.rpc('demarrer_chrono', {
			p_espace: espaceId,
			p_client: valeurs.client_id ?? null,
			p_projet: valeurs.projet_id ?? null,
			p_note: valeurs.note ?? null
		});
		if (error) throw error;
	}
	await chargerChrono(espaceId);
	// Ancienne base : le lien est posé ensuite
	if (restant && chrono.enCours) await modifier(restant);
	chrono.version++;
	chrono.remplace = precedent && chrono.enCours ? { id: precedent, nouveau: chrono.enCours.id, espaceId } : null;
	if (avant && chrono.enCours) garderInterrompu({ ...avant, pour: chrono.enCours.id });
}

/** Annule le remplacement : le nouveau chrono part à la corbeille, le précédent repart. */
export async function annulerRemplacement() {
	const r = chrono.remplace;
	if (!r) return;
	chrono.remplace = null;
	garderInterrompu(null);
	const a = await supabase.from('temps').update({ deleted_at: new Date().toISOString() }).eq('id', r.nouveau);
	if (a.error) throw a.error;
	const b = await supabase.from('temps').update({ fin: null }).eq('id', r.id);
	if (b.error) throw b.error;
	await chargerChrono(r.espaceId);
	chrono.version++;
}

/** Arrête le chrono, à maintenant ou à une heure donnée. @param {Date} [a] */
export async function arreter(a) {
	if (!chrono.enCours) return;
	const fin = a ?? new Date();
	const { error } = await supabase.from('temps').update({ fin: fin.toISOString() }).eq('id', chrono.enCours.id);
	if (error) throw error;
	const id = chrono.enCours.id;
	chrono.enCours = null;
	chrono.etiquettes = [];
	chrono.version++;
	// Ce chrono en avait interrompu un autre : on propose de le reprendre
	if (chrono.interrompu?.pour === id) {
		chrono.reprise = chrono.interrompu;
		garderInterrompu(null);
	}
}

/** Supprime le chrono en cours (lancé par erreur) : il part à la corbeille, sans temps enregistré. */
export async function supprimerChrono() {
	if (!chrono.enCours) return;
	const { error } = await supabase.from('temps').update({ deleted_at: new Date().toISOString() }).eq('id', chrono.enCours.id);
	if (error) throw error;
	chrono.enCours = null;
	chrono.etiquettes = [];
	chrono.version++;
}

/** Reprend le chrono interrompu : nouveau temps avec le même client, projet, description et étiquettes. */
export async function reprendre() {
	const r = chrono.reprise;
	chrono.reprise = null;
	if (!r) return;
	await demarrer(r.espaceId, r);
	chrono.remplace = null;
	if (r.entreprise_id) await modifier({ entreprise_id: r.entreprise_id });
	if (r.tache_id) await modifier({ tache_id: r.tache_id });
	if (r.chose_id) await modifier({ chose_id: r.chose_id });
	if (r.facturable === false) await modifier({ facturable: false });
	for (const e of r.etiquettes ?? []) if (!chrono.etiquettes.includes(e)) await basculerEtiquette(e);
}

/**
 * Pause : le temps écoulé est enregistré (le chrono s'arrête) ; ses informations sont gardées
 * pour relancer un chrono identique. Sans reprise, le temps reste enregistré tel quel.
 */
export async function pauser() {
	const c = chrono.enCours;
	if (!c) return;
	const infos = { ...infosDe(c, [...chrono.etiquettes]), id: c.id, depuis: new Date().toISOString() };
	await arreter(new Date(infos.depuis));
	chrono.reprise = null;
	if (pauseServeur) {
		const { error } = await supabase.from('temps').update({ en_pause: true }).eq('id', c.id);
		if (error) throw error;
	}
	garderPause(infos);
}

/** Fin de pause : nouveau chrono identique, qui démarre maintenant. */
export async function reprendrePause() {
	const p = chrono.pause;
	if (!p) return;
	garderPause(null);
	chrono.reprise = p;
	await reprendre();
}

/** Abandonne la pause (le temps déjà enregistré reste). */
export async function terminerPause() {
	const p = chrono.pause;
	garderPause(null);
	if (p?.id && pauseServeur) {
		const { error } = await supabase.from('temps').update({ en_pause: false }).eq('id', p.id);
		if (error) throw error;
	}
}

/** Met à jour le chrono en cours (client, projet, note…). @param {Record<string, any>} champs */
export async function modifier(champs) {
	if (!chrono.enCours) return;
	Object.assign(chrono.enCours, champs);
	const { error } = await supabase.from('temps').update(champs).eq('id', chrono.enCours.id);
	if (error) throw error;
}

/** Coche ou décoche une étiquette sur le chrono en cours. @param {string} etiquetteId */
export async function basculerEtiquette(etiquetteId) {
	if (!chrono.enCours) return;
	const t = chrono.enCours;
	if (chrono.etiquettes.includes(etiquetteId)) {
		chrono.etiquettes = chrono.etiquettes.filter((id) => id !== etiquetteId);
		const { error } = await supabase.from('temps_etiquettes').delete().eq('temps_id', t.id).eq('etiquette_id', etiquetteId);
		if (error) throw error;
	} else {
		chrono.etiquettes = [...chrono.etiquettes, etiquetteId];
		const { error } = await supabase
			.from('temps_etiquettes')
			.insert({ temps_id: t.id, etiquette_id: etiquetteId, espace_id: t.espace_id });
		if (error) throw error;
	}
}

/** Confirme que le chrono doit continuer (rappel horaire). */
export async function confirmer() {
	await modifier({ derniere_confirmation: new Date().toISOString() });
}
