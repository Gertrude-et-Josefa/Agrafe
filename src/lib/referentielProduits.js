import { supabase } from '#lib/supabase.js';

/**
 * Référentiel viticole vu depuis un espace (migration 47) : lignes par code INAO,
 * recherche pour la saisie, cépages, libellés les plus proches.
 * Les codes du pack (NC8, interpro, négociant, accise) ne viennent que si l'espace a le pack.
 */

const ABREVIATIONS = /** @type {Record<string, string>} */ ({ rg: 'rouge', bl: 'blanc', rs: 'rose', n: 'noir', b: 'blanc', g: 'gris', vdn: 'naturel' });
const PETITS = new Set(['de', 'du', 'des', 'la', 'le', 'les', 'aop', 'aoc', 'igp', 'et', 'en', 'ou', 'sur', 'vin', 'vins']);

/** Mots d'un libellé, comme dans la base (_mots_libelle) @param {string | null | undefined} s */
export function motsLibelle(s) {
	const mots = String(s ?? '')
		.normalize('NFD')
		.replace(/\p{Diacritic}/gu, '')
		.toLowerCase()
		.replace(/[^a-z0-9]+/g, ' ')
		.replace(/\bvsig\b/g, 'sans ig')
		.split(' ')
		.map((w) => ABREVIATIONS[w] ?? w)
		.filter((w) => w.length > 1 && !PETITS.has(w));
	return [...new Set(mots)];
}

/** Ressemblance de 0 à 1 entre deux libellés (« COTES CATALANES RG SYRAH N » et « Côtes Catalanes rouge Syrah noir » : 1)
 * @param {string | null | undefined} a @param {string | null | undefined} b */
export function ressemblance(a, b) {
	const x = motsLibelle(a);
	const y = motsLibelle(b);
	if (!x.length || !y.length) return 0;
	const communs = x.filter((m) => y.includes(m)).length;
	return communs / new Set([...x, ...y]).size;
}

/** Code INAO écrit comme dans le référentiel @param {string | null | undefined} c */
export const codeNormal = (c) => String(c ?? '').trim().toUpperCase().replace(/\s+/g, ' ');

/** @param {string} espaceId @param {string[]} codes @returns {Promise<Map<string, any>>} */
export async function lignesParCode(espaceId, codes) {
	const liste = [...new Set(codes.map(codeNormal).filter(Boolean))];
	/** @type {Map<string, any>} */
	const m = new Map();
	if (!liste.length) return m;
	const { data, error } = await supabase.rpc('referentiel_codes', { p_espace: espaceId, p_codes: liste });
	if (error) throw error;
	for (const r of data ?? []) m.set(r.code_inao, r);
	return m;
}

/** @param {string} espaceId @param {string} texte @returns {Promise<any[]>} */
export async function chercher(espaceId, texte) {
	const { data, error } = await supabase.rpc('chercher_referentiel', { p_espace: espaceId, p_texte: texte });
	if (error) throw error;
	return data ?? [];
}

/** @param {string} espaceId @param {string} code @returns {Promise<any[]>} */
export async function cepages(espaceId, code) {
	const { data, error } = await supabase.rpc('cepages_referentiel', { p_espace: espaceId, p_code: code });
	if (error) throw error;
	return data ?? [];
}

/** @param {string} espaceId @param {string} libelle @param {number} [limite] @returns {Promise<any[]>} */
export async function proches(espaceId, libelle, limite = 3) {
	const { data, error } = await supabase.rpc('proches_referentiel', { p_espace: espaceId, p_libelle: libelle, p_limite: limite });
	if (error) throw error;
	return data ?? [];
}

/** Message prêt à envoyer à Gertrude & Josefa pour un produit introuvable
 * @param {{ code: string, libelle: string, entreprise?: string }} p */
export function lienContact(p) {
	const sujet = `Agrafe · Produit absent du référentiel · ${p.code}`;
	const corps = `Code produit : ${p.code}\nLibellé lu : ${p.libelle || '–'}${p.entreprise ? `\nEntreprise : ${p.entreprise}` : ''}\n`;
	return `mailto:contact@gertrudeetjosefa.fr?subject=${encodeURIComponent(sujet)}&body=${encodeURIComponent(corps)}`;
}

/** Listes pour les filtres : SIQO, vignobles, couleurs, types (une fois par session) */
/** @type {Promise<{ siqo: string[], vignoble: string[], couleur: string[], type: string[] }> | null} */
let valeursEnCours = null;
export function valeursFiltres() {
	valeursEnCours ??= Promise.resolve(supabase.rpc('valeurs_referentiel')).then(({ data, error }) => {
		if (error) {
			valeursEnCours = null;
			throw error;
		}
		return data ?? { siqo: [], vignoble: [], couleur: [], type: [] };
	});
	return valeursEnCours;
}

/** Lignes du référentiel (cépages compris) selon le texte et les filtres
 * @param {string} espaceId @param {string} texte @param {{ siqo?: string, vignoble?: string, couleur?: string, type?: string }} f
 * @returns {Promise<any[]>} */
export async function filtrer(espaceId, texte, f) {
	const { data, error } = await supabase.rpc('filtrer_referentiel', {
		p_espace: espaceId,
		p_texte: texte,
		p_siqo: f.siqo || null,
		p_vignoble: f.vignoble || null,
		p_couleur: f.couleur || null,
		p_type: f.type || null,
		p_limite: 80
	});
	if (error) throw error;
	return data ?? [];
}
