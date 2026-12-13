import { supabase } from '#lib/supabase.js';

/** @typedef {{ id: string, type: 'prestataire' | 'entreprise', nom: string, pack: string | null, packs?: string[] }} Espace */

const CLE = 'agrafe.espaceActif';

/** Espaces de l'utilisateur et espace en cours. */
export const espaces = $state({
	/** @type {Espace[]} */
	liste: [],
	/** @type {string | null} */
	actifId: null,
	charge: false
});

/** @returns {Espace | null} */
export function espaceActif() {
	return espaces.liste.find((e) => e.id === espaces.actifId) ?? null;
}

export async function chargerEspaces() {
	const { data, error } = await supabase
		.from('espaces')
		.select('id, type, nom, pack')
		.is('deleted_at', null)
		.order('created_at');
	if (error) throw error;
	// Packs régionaux (migration 37) : lus à part pour ne rien bloquer si la base n'est pas à jour
	const packs = await supabase.from('espaces').select('id, packs').is('deleted_at', null);
	const parId = new Map((packs.error ? [] : (packs.data ?? [])).map((e) => [e.id, e.packs ?? []]));
	espaces.liste = (data ?? []).map((e) => ({ ...e, packs: parId.get(e.id) ?? [] }));
	let memorise = null;
	try {
		memorise = localStorage.getItem(CLE);
	} catch {}
	espaces.actifId = espaces.liste.some((e) => e.id === memorise) ? memorise : (espaces.liste[0]?.id ?? null);
	espaces.charge = true;
}

/** @param {string} id */
export function choisirEspace(id) {
	espaces.actifId = id;
	try {
		localStorage.setItem(CLE, id);
	} catch {}
}
