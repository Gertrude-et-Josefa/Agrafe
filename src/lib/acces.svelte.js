// Accès des clients : sites où l'on réalise les tâches (douane, interprofession…),
// avec l'identifiant à coller. Agrafe ne garde jamais de mot de passe.
import { supabase } from '#lib/supabase.js';
import { taches } from '#lib/taches.svelte.js';
import { ref } from '#lib/referentiel.svelte.js';

export const acces = $state({
	/** @type {any[]} */ liste: [],
	/** sites du prestataire (migration 29) @type {any[]} */ sites: [],
	sitesDisponibles: true,
	/** la base connaît les accès (migration 28 passée) ? */
	disponible: true,
	/** @type {string | null} */ espaceId: null
});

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
	const s = await supabase.from('sites').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('ordre');
	acces.sitesDisponibles = !s.error;
	acces.sites = s.data ?? [];
}

/** @param {any} a */
export const siteDe = (a) => (a.site_id ? (acces.sites.find((x) => x.id === a.site_id) ?? null) : null);
/** Type et lien d'un accès : ceux de son site s'il en a un @param {any} a */
export const typeDe = (a) => siteDe(a)?.type ?? a.type ?? '';
/** @param {any} a */
export const urlDe = (a) => siteDe(a)?.url ?? a.url ?? '';
/** @param {any} a */
const cataloguesDe = (a) => (a.site_id ? (siteDe(a)?.catalogues ?? []) : (a.catalogues ?? []));

// ------------------------------------------------------------------ sites

/** @param {Record<string, any>} valeurs */
export async function creerSite(valeurs) {
	const { data, error } = await supabase
		.from('sites')
		.insert({ ...valeurs, espace_id: taches.espaceId, ordre: acces.sites.length })
		.select()
		.single();
	if (error) throw error;
	acces.sites = [...acces.sites, data];
}
/** @param {any} site @param {Record<string, any>} valeurs */
export async function modifierSite(site, valeurs) {
	const { data, error } = await supabase.from('sites').update(valeurs).eq('id', site.id).select().single();
	if (error) throw error;
	acces.sites = acces.sites.map((x) => (x.id === site.id ? data : x));
}
/** @param {any} site */
export async function supprimerSite(site) {
	const { error } = await supabase.from('sites').update({ deleted_at: new Date().toISOString() }).eq('id', site.id);
	if (error) throw error;
	acces.sites = acces.sites.filter((x) => x.id !== site.id);
	acces.liste = acces.liste.filter((x) => x.site_id !== site.id);
}

/** @param {string} clientId */
export const accesDuClient = (clientId) => acces.liste.filter((a) => a.client_id === clientId);

/** Accès affectés à une tâche (même client, entreprise compatible, tâche du catalogue choisie) @param {any} t */
export function accesDeTache(t) {
	const clientId = t.client_id ?? ref.entreprises.find((e) => e.id === t.entreprise_id)?.client_id;
	if (!t.catalogue_id) return [];
	const duClient = clientId
		? acces.liste.filter(
				(a) => a.client_id === clientId && (!a.site_id || siteDe(a)) && (!a.entreprise_id || a.entreprise_id === t.entreprise_id) && cataloguesDe(a).includes(t.catalogue_id)
			)
		: [];
	// Les sites de la tâche sans identifiant pour ce client s'ouvrent quand même
	const sansIdentifiant = acces.sites
		.filter((s) => (s.catalogues ?? []).includes(t.catalogue_id) && !duClient.some((a) => a.site_id === s.id))
		.map((s) => ({ id: `site-${s.id}`, site_id: s.id }));
	return [...duClient, ...sansIdentifiant];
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
	window.open(urlDe(a), '_blank', 'noopener');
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
