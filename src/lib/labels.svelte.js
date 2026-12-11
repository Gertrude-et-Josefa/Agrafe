import { supabase } from '#lib/supabase.js';
import { espaceActif } from '#lib/espace.svelte.js';

/** Labels des cuvées (HVE, Vegan…), propres à l'espace : Référentiel > Labels */
export const labels = $state({
	/** @type {any[]} */
	liste: [],
	disponibles: true,
	/** @type {string | null} */
	espaceId: null
});

export async function chargerLabels() {
	const esp = espaceActif()?.id ?? null;
	if (!esp) return;
	const { data, error } = await supabase.from('labels').select('*').eq('espace_id', esp).is('deleted_at', null).order('ordre').order('nom');
	if (error) {
		labels.disponibles = false;
		return;
	}
	labels.disponibles = true;
	labels.espaceId = esp;
	labels.liste = data ?? [];
}

/** @param {string} nom */
export async function creerLabel(nom) {
	const { data, error } = await supabase
		.from('labels')
		.insert({ espace_id: espaceActif()?.id, nom, ordre: labels.liste.length })
		.select()
		.single();
	if (error) throw error;
	labels.liste = [...labels.liste, data];
}

/** @param {any} l @param {Record<string, any>} valeurs */
export async function modifierLabel(l, valeurs) {
	const { error } = await supabase.from('labels').update(valeurs).eq('id', l.id);
	if (error) throw error;
	Object.assign(l, valeurs);
	if (valeurs.deleted_at) labels.liste = labels.liste.filter((x) => x.id !== l.id);
}

/** @param {string} id */
export const nomLabel = (id) => labels.liste.find((l) => l.id === id)?.nom ?? '';
