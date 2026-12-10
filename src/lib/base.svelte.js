import { supabase } from '#lib/supabase.js';

/**
 * Base de données : onglets, colonnes et lignes gérés par l'utilisateur.
 * Les lignes d'un onglet sont chargées à la demande (un onglet peut en compter des milliers).
 */
export const base = $state({
	/** @type {any[]} */ onglets: [],
	/** @type {any[]} */ colonnes: [],
	/** lignes par onglet @type {Record<string, any[]>} */ lignes: {},
	/** @type {Record<string, boolean>} */ charge: {},
	disponible: true,
	/** @type {string | null} */ espaceId: null
});

export const TYPES_COLONNES = [
	{ valeur: 'texte', libelle: 'Texte' },
	{ valeur: 'nombre', libelle: 'Nombre' },
	{ valeur: 'liste', libelle: 'Liste' },
	{ valeur: 'lien', libelle: 'Lien vers un onglet' },
	{ valeur: 'code', libelle: 'Code' }
];

/** @param {string | null} espaceId */
export async function chargerBase(espaceId) {
	if (!espaceId) return;
	base.espaceId = espaceId;
	const [o, c] = await Promise.all([
		supabase.from('bases_onglets').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('ordre'),
		supabase.from('bases_colonnes').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('ordre')
	]);
	if (o.error || c.error) {
		base.disponible = false;
		return;
	}
	base.disponible = true;
	base.onglets = o.data ?? [];
	base.colonnes = c.data ?? [];
	base.lignes = {};
	base.charge = {};
}

export const ongletsActifs = () => base.onglets.filter((o) => !o.archived_at);
/** @param {string | null | undefined} cle */
export const ongletParOrigine = (cle) => ongletsActifs().find((o) => o.origine === cle) ?? null;
/** @param {string} ongletId */
export const colonnesDe = (ongletId) => base.colonnes.filter((c) => c.onglet_id === ongletId).sort((a, b) => a.ordre - b.ordre);
/** @param {string} ongletId @param {string} cle */
export const colonneCle = (ongletId, cle) => colonnesDe(ongletId).find((c) => c.cle === cle) ?? null;

/** Lignes d'un onglet, par paquets de 1000 @param {string} ongletId */
export async function chargerLignes(ongletId, forcer = false) {
	if (base.charge[ongletId] && !forcer) return;
	/** @type {any[]} */
	const toutes = [];
	for (let debut = 0; ; debut += 1000) {
		const { data, error } = await supabase
			.from('bases_lignes')
			.select('id, onglet_id, valeurs')
			.eq('onglet_id', ongletId)
			.is('deleted_at', null)
			.order('created_at')
			.order('id')
			.range(debut, debut + 999);
		if (error) throw error;
		toutes.push(...(data ?? []));
		if (!data || data.length < 1000) break;
	}
	base.lignes[ongletId] = toutes;
	base.charge[ongletId] = true;
	// Les onglets liés servent à afficher les noms
	for (const c of colonnesDe(ongletId)) if (c.type === 'lien' && c.onglet_lie_id && c.onglet_lie_id !== ongletId) await chargerLignes(c.onglet_lie_id);
}

/** Nom affiché d'une ligne : sa première colonne @param {string | null | undefined} ligneId */
export function nomLigne(ligneId) {
	if (!ligneId) return '';
	for (const [ongletId, lignes] of Object.entries(base.lignes)) {
		const l = lignes.find((x) => x.id === ligneId);
		if (l) {
			const premiere = colonnesDe(ongletId)[0];
			return premiere ? String(l.valeurs[premiere.id] ?? '') : '';
		}
	}
	return '';
}

/** Valeur lisible d'une cellule @param {any} ligne @param {any} colonne */
export function texteCellule(ligne, colonne) {
	const v = ligne.valeurs?.[colonne.id];
	if (v === null || v === undefined || v === '') return '';
	if (colonne.type === 'lien') return nomLigne(v);
	return String(v);
}

// ---------------------------------------------------------------- écriture

/** @param {string} table @param {Record<string, any>} valeurs */
async function inserer(table, valeurs) {
	const { data, error } = await supabase
		.from(table)
		.insert({ espace_id: base.espaceId, ...valeurs })
		.select()
		.single();
	if (error) throw error;
	return data;
}

/** @param {string} nom */
export async function creerOnglet(nom) {
	const ordre = Math.max(0, ...base.onglets.map((o) => o.ordre)) + 1;
	const o = await inserer('bases_onglets', { nom: nom.trim(), ordre });
	const c = await inserer('bases_colonnes', { onglet_id: o.id, nom: 'Nom', type: 'texte', ordre: 1 });
	base.onglets = [...base.onglets, o];
	base.colonnes = [...base.colonnes, c];
	base.lignes[o.id] = [];
	base.charge[o.id] = true;
	return o;
}

/** @param {'bases_onglets' | 'bases_colonnes' | 'bases_lignes'} table @param {string} id @param {Record<string, any>} valeurs */
export async function modifierBase(table, id, valeurs) {
	const { error } = await supabase.from(table).update(valeurs).eq('id', id);
	if (error) throw error;
	if (table === 'bases_onglets') {
		const o = base.onglets.find((x) => x.id === id);
		if (o) Object.assign(o, valeurs);
		if (valeurs.deleted_at) base.onglets = base.onglets.filter((x) => x.id !== id);
	} else if (table === 'bases_colonnes') {
		const c = base.colonnes.find((x) => x.id === id);
		if (c) Object.assign(c, valeurs);
		if (valeurs.deleted_at) base.colonnes = base.colonnes.filter((x) => x.id !== id);
	} else {
		for (const k of Object.keys(base.lignes)) {
			const l = base.lignes[k].find((x) => x.id === id);
			if (l) Object.assign(l, valeurs);
			if (valeurs.deleted_at) base.lignes[k] = base.lignes[k].filter((x) => x.id !== id);
		}
	}
}

/** @param {string} ongletId @param {{ nom: string, type: string, onglet_lie_id?: string | null }} v */
export async function creerColonne(ongletId, v) {
	const ordre = Math.max(0, ...colonnesDe(ongletId).map((c) => c.ordre)) + 1;
	const c = await inserer('bases_colonnes', { onglet_id: ongletId, nom: v.nom.trim(), type: v.type, onglet_lie_id: v.type === 'lien' ? v.onglet_lie_id : null, ordre });
	base.colonnes = [...base.colonnes, c];
	if (c.onglet_lie_id) await chargerLignes(c.onglet_lie_id);
	return c;
}

/** Ajoute des valeurs à la liste d'une colonne si elles manquent @param {any} colonne @param {string[]} valeurs */
export async function completerOptions(colonne, valeurs) {
	const nouvelles = [...new Set(valeurs.map((v) => v.trim()).filter((v) => v && !colonne.options.includes(v)))];
	if (!nouvelles.length) return;
	await modifierBase('bases_colonnes', colonne.id, { options: [...colonne.options, ...nouvelles] });
}

/** @param {string} ongletId @param {Record<string, any>} valeurs */
export async function creerLigne(ongletId, valeurs) {
	const l = await inserer('bases_lignes', { onglet_id: ongletId, valeurs });
	base.lignes[ongletId] = [...(base.lignes[ongletId] ?? []), l];
	return l;
}

/**
 * Import en masse : les lignes sont envoyées par paquets de 500.
 * @param {string} ongletId @param {Record<string, any>[]} lignes @param {(n: number) => void} [progres]
 */
export async function importerLignes(ongletId, lignes, progres = () => {}) {
	let n = 0;
	for (let i = 0; i < lignes.length; i += 500) {
		const { data, error } = await supabase.rpc('importer_lignes', { p_onglet: ongletId, p_lignes: lignes.slice(i, i + 500) });
		if (error) throw error;
		n += data ?? 0;
		progres(n);
	}
	await chargerLignes(ongletId, true);
	return n;
}

/**
 * Trouve (ou crée) la ligne d'un onglet lié dont le nom correspond.
 * @param {string} ongletId @param {string} nom @param {Map<string, string>} [cache]
 */
export async function ligneParNom(ongletId, nom, cache) {
	const cle = nom.trim().toLowerCase();
	if (!cle) return null;
	if (cache?.has(ongletId + '|' + cle)) return cache.get(ongletId + '|' + cle) ?? null;
	await chargerLignes(ongletId);
	const premiere = colonnesDe(ongletId)[0];
	if (!premiere) return null;
	let l = (base.lignes[ongletId] ?? []).find((x) => String(x.valeurs[premiere.id] ?? '').trim().toLowerCase() === cle);
	if (!l) l = await creerLigne(ongletId, { [premiere.id]: nom.trim() });
	cache?.set(ongletId + '|' + cle, l.id);
	return l.id;
}

// ---------------------------------------------------------------- CSV

/**
 * Lit un CSV (virgule, point-virgule ou tabulation ; guillemets).
 * @param {string} texte @returns {string[][]}
 */
export function lireCSV(texte) {
	texte = texte.replace(/^﻿/, '');
	const premiere = texte.split(/\r?\n/, 1)[0] ?? '';
	const compte = (/** @type {string} */ c) => premiere.split(c).length;
	const sep = [';', '\t', ','].sort((a, b) => compte(b) - compte(a))[0];
	/** @type {string[][]} */
	const lignes = [];
	let ligne = [];
	let champ = '';
	let guillemets = false;
	for (let i = 0; i < texte.length; i++) {
		const c = texte[i];
		if (guillemets) {
			if (c === '"' && texte[i + 1] === '"') {
				champ += '"';
				i++;
			} else if (c === '"') guillemets = false;
			else champ += c;
		} else if (c === '"') guillemets = true;
		else if (c === sep) {
			ligne.push(champ);
			champ = '';
		} else if (c === '\n' || c === '\r') {
			if (c === '\r' && texte[i + 1] === '\n') i++;
			ligne.push(champ);
			lignes.push(ligne);
			ligne = [];
			champ = '';
		} else champ += c;
	}
	if (champ || ligne.length) {
		ligne.push(champ);
		lignes.push(ligne);
	}
	return lignes.filter((l) => l.some((x) => x.trim()));
}
