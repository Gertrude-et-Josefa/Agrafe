// Accès des clients : sites où l'on réalise les tâches (douane, interprofession…),
// avec l'identifiant à coller. Agrafe ne garde jamais de mot de passe.
import { supabase } from '#lib/supabase.js';
import { taches } from '#lib/taches.svelte.js';
import { ref } from '#lib/referentiel.svelte.js';

export const acces = $state({
	/** @type {any[]} */ liste: [],
	/** la base connaît les accès (migration 28 passée) ? */
	disponible: true,
	/** @type {string | null} */ espaceId: null
});

/** Types proposés à la saisie */
export const TYPES_ACCES = ['Douane', 'Interprofession', 'ODG', 'Organisme certificateur', 'Logiciel', 'Banque'];

/** Charge une fois par espace @param {boolean} [forcer] */
export async function chargerAcces(forcer = false) {
	const espaceId = taches.espaceId;
	if (!espaceId || (!forcer && acces.espaceId === espaceId)) return;
	const { data, error } = await supabase.from('acces_clients').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('ordre');
	acces.espaceId = espaceId;
	if (error) {
		acces.disponible = false;
		acces.liste = [];
		return;
	}
	acces.disponible = true;
	acces.liste = data ?? [];
}

/** @param {string} clientId */
export const accesDuClient = (clientId) => acces.liste.filter((a) => a.client_id === clientId);

/** Accès affectés à une tâche (même client, entreprise compatible, tâche du catalogue choisie) @param {any} t */
export function accesDeTache(t) {
	const clientId = t.client_id ?? ref.entreprises.find((e) => e.id === t.entreprise_id)?.client_id;
	if (!clientId || !t.catalogue_id) return [];
	return acces.liste.filter(
		(a) => a.client_id === clientId && (!a.entreprise_id || a.entreprise_id === t.entreprise_id) && (a.catalogues ?? []).includes(t.catalogue_id)
	);
}

/** @param {string} clientId @param {Record<string, any>} valeurs */
export async function creerAcces(clientId, valeurs) {
	const { data, error } = await supabase
		.from('acces_clients')
		.insert({ ...valeurs, client_id: clientId, espace_id: taches.espaceId, ordre: accesDuClient(clientId).length })
		.select()
		.single();
	if (error) throw error;
	acces.liste = [...acces.liste, data];
	return data;
}

/** @param {any} a @param {Record<string, any>} valeurs */
export async function modifierAcces(a, valeurs) {
	const { data, error } = await supabase.from('acces_clients').update(valeurs).eq('id', a.id).select().single();
	if (error) throw error;
	acces.liste = acces.liste.map((x) => (x.id === a.id ? data : x));
}

/** Met un accès à la corbeille @param {any} a */
export async function supprimerAcces(a) {
	const { error } = await supabase.from('acces_clients').update({ deleted_at: new Date().toISOString() }).eq('id', a.id);
	if (error) throw error;
	acces.liste = acces.liste.filter((x) => x.id !== a.id);
}

/**
 * Copie l'identifiant puis ouvre le site. Les deux partent du même clic,
 * sinon le navigateur bloque la nouvelle fenêtre.
 * @param {any} a @returns {boolean} identifiant copié ?
 */
export function ouvrirAcces(a) {
	const copie = a.identifiant ? copierTout(a.identifiant) : false;
	window.open(a.url, '_blank', 'noopener');
	return copie;
}

/**
 * Copie immédiate, avant que la nouvelle fenêtre ne prenne la main
 * (la copie différée échoue dès que la page perd le focus).
 * @param {string} texte
 */
function copierTout(texte) {
	let ok = false;
	try {
		const zone = document.createElement('textarea');
		zone.value = texte;
		zone.setAttribute('readonly', '');
		zone.style.position = 'fixed';
		zone.style.opacity = '0';
		document.body.appendChild(zone);
		zone.select();
		ok = document.execCommand('copy');
		zone.remove();
	} catch {
		ok = false;
	}
	if (!ok && navigator.clipboard) {
		navigator.clipboard.writeText(texte).catch(() => {});
		ok = true;
	}
	return ok;
}
