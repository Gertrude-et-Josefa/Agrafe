import { supabase } from '#lib/supabase.js';

/**
 * Clients, projets, étiquettes et réglages de l'espace actif (archivés compris,
 * pour garder leur nom sur les temps passés ; seuls les actifs sont proposés),
 * chargés une fois et partagés par toutes les pages.
 */
export const ref = $state({
	/** @type {any[]} */ clients: [],
	/** @type {any[]} */ projets: [],
	/** @type {any[]} */ entreprises: [],
	/** la base connaît-elle les entreprises (migration 6 passée) ? */
	avecEntreprises: false,
	/** @type {any[]} */ etiquettes: [],
	reglages: { arrondi_minutes: 15, objectif_jour_minutes: 180, taux_horaire: null },
	/** @type {string | null} */ espaceId: null
});

/** @param {string | null} espaceId */
export async function chargerReferentiel(espaceId) {
	if (!espaceId) return;
	const [c, p, e, r, en] = await Promise.all([
		supabase.from('clients').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('nom'),
		supabase.from('projets').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('nom'),
		supabase.from('etiquettes').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('nom'),
		supabase.from('reglages_temps').select('*').eq('espace_id', espaceId).maybeSingle(),
		supabase.from('entreprises').select('*').eq('espace_id', espaceId).is('deleted_at', null).order('nom')
	]);
	for (const res of [c, p, e, r]) if (res.error) throw res.error;
	// Avant la migration 6, la table n'existe pas encore : liste vide
	// Les entreprises et projets d'un client supprimé ne sont plus proposés
	const clientsConnus = new Set((c.data ?? []).map((x) => x.id));
	ref.entreprises = en.error ? [] : (en.data ?? []).filter((x) => clientsConnus.has(x.client_id));
	ref.avecEntreprises = !en.error;
	ref.clients = c.data ?? [];
	ref.projets = (p.data ?? []).filter((x) => (c.data ?? []).some((cl) => cl.id === x.client_id));
	ref.etiquettes = e.data ?? [];
	ref.reglages = r.data ?? { arrondi_minutes: 15, objectif_jour_minutes: 180, taux_horaire: null };
	ref.espaceId = espaceId;
	await etiquettesParDefaut();
}

/** Les étiquettes « téléphone » et « déplacement » (liées aux interrupteurs du chrono) existent toujours. */
async function etiquettesParDefaut() {
	try {
		if (!ref.etiquettes.some((e) => /^(t[ée]l[ée]phone|appel)$/i.test(e.nom.trim()))) await creerEtiquette('téléphone');
		if (!ref.etiquettes.some((e) => e.compte_deplacement)) await creerEtiquette('déplacement', true);
	} catch {
		// déjà créées ailleurs entre-temps : rien à faire
	}
}

/** @param {string | null} id */
export function nomClient(id) {
	return ref.clients.find((c) => c.id === id)?.nom ?? '';
}

/** @param {string | null} id */
export function nomProjet(id) {
	return ref.projets.find((p) => p.id === id)?.nom ?? '';
}

/** @param {{ archived_at?: string | null }} x */
export const actif = (x) => !x.archived_at;

/** Clients proposés à la saisie (non archivés) */
export function clientsActifs() {
	return ref.clients.filter(actif);
}

/** Étiquettes proposées à la saisie (non archivées) */
export function etiquettesActives() {
	return ref.etiquettes.filter(actif);
}

/** Projets proposés pour un client (non archivés) @param {string | null} clientId */
export function projetsDuClient(clientId) {
	return ref.projets.filter((p) => p.client_id === clientId && actif(p));
}

/** Entreprises proposées pour un client (non archivées) @param {string | null} clientId */
export function entreprisesDuClient(clientId) {
	return ref.entreprises.filter((x) => x.client_id === clientId && actif(x));
}

/** Entreprise par défaut d'un client (si elle est toujours active) @param {string | null} clientId */
export function entrepriseParDefaut(clientId) {
	const id = ref.clients.find((c) => c.id === clientId)?.entreprise_defaut_id;
	return id && entreprisesDuClient(clientId).some((e) => e.id === id) ? id : null;
}

/** @param {string | null} id */
export function nomEntreprise(id) {
	return ref.entreprises.find((x) => x.id === id)?.nom ?? '';
}

/**
 * Crée une entreprise pour un client et l'ajoute à la liste.
 * @param {string} clientId @param {string} nom @param {{ siret?: string | null, adresse?: string | null }} [infos]
 */
export async function creerEntreprise(clientId, nom, infos = {}) {
	if (!nom.trim()) throw new Error("Le nom de l'entreprise est vide.");
	const premiere = !ref.entreprises.some((e) => e.client_id === clientId && !e.deleted_at);
	const { data, error } = await supabase
		.from('entreprises')
		.insert({ espace_id: ref.espaceId, client_id: clientId, nom: nom.trim(), siret: infos.siret?.trim() || null, adresse: infos.adresse ?? null })
		.select()
		.single();
	if (error) throw error;
	ref.entreprises = [...ref.entreprises, data].sort((a, b) => a.nom.localeCompare(b.nom));
	// La première entreprise créée devient l'entreprise par défaut du client
	if (premiere) {
		const { error: e2 } = await supabase.from('clients').update({ entreprise_defaut_id: data.id }).eq('id', clientId);
		const c = ref.clients.find((x) => x.id === clientId);
		if (!e2 && c) c.entreprise_defaut_id = data.id;
	}
	return data;
}

/**
 * Archiver (réversible) ou désarchiver un client, un projet ou une étiquette.
 * @param {'clients' | 'projets' | 'etiquettes' | 'entreprises'} table @param {string} id @param {boolean} archiver
 */
export async function archiver(table, id, archiver = true) {
	const archived_at = archiver ? new Date().toISOString() : null;
	const { error } = await supabase.from(table).update({ archived_at }).eq('id', id);
	if (error) throw error;
	const ligne = ref[table].find((x) => x.id === id);
	if (ligne) ligne.archived_at = archived_at;
}

/**
 * Supprimer : part dans la corbeille (30 jours), disparaît des listes.
 * @param {'clients' | 'projets' | 'etiquettes' | 'entreprises'} table @param {string} id
 */
export async function supprimer(table, id) {
	const { error } = await supabase.from(table).update({ deleted_at: new Date().toISOString() }).eq('id', id);
	if (error) throw error;
	ref[table] = ref[table].filter((x) => x.id !== id);
}

/**
 * Crée un projet pour un client et l'ajoute à la liste.
 * @param {string} clientId @param {string} nom
 */
export async function creerProjet(clientId, nom) {
	if (!nom.replace(/^#/, '').trim()) throw new Error('Le nom du projet est vide.');
	const { data, error } = await supabase
		.from('projets')
		.insert({ espace_id: ref.espaceId, client_id: clientId, nom: nom.replace(/^#/, '').trim() })
		.select()
		.single();
	if (error) throw error;
	ref.projets = [...ref.projets, data].sort((a, b) => a.nom.localeCompare(b.nom));
	return data;
}

/**
 * Crée un client (nom seul, la fiche se complète ensuite dans Clients) et l'ajoute à la liste.
 * @param {string} nom
 */
export async function creerClient(nom) {
	const { data, error } = await supabase
		.from('clients')
		.insert({ espace_id: ref.espaceId, nom: nom.replace(/^@/, '').trim() })
		.select()
		.single();
	if (error) throw error;
	ref.clients = [...ref.clients, data].sort((a, b) => a.nom.localeCompare(b.nom));
	return data;
}

/**
 * Crée une étiquette et l'ajoute à la liste.
 * @param {string} nom @param {boolean} [deplacement]
 */
export async function creerEtiquette(nom, deplacement = false) {
	const { data, error } = await supabase
		.from('etiquettes')
		.insert({ espace_id: ref.espaceId, nom: nom.replace(/^\+/, '').trim(), compte_deplacement: deplacement })
		.select()
		.single();
	if (error) throw error;
	ref.etiquettes = [...ref.etiquettes, data].sort((a, b) => a.nom.localeCompare(b.nom));
	return data;
}

/** Étiquette liée à l'interrupteur Appel (📞) ou Déplacement (🚗) : ni archivable ni supprimable. @param {any} e */
export function etiquetteSpeciale(e) {
	if (/^(t[ée]l[ée]phone|appel)$/i.test(e.nom.trim())) return '📞';
	if (e.compte_deplacement) return '🚗';
	return null;
}

/**
 * Nom affiché pour un temps : son entreprise, sinon l'entreprise par défaut du client, sinon le client.
 * @param {{ client_id?: string | null, entreprise_id?: string | null }} t
 */
export function nomAffiche(t) {
	const defaut = ref.clients.find((c) => c.id === t.client_id)?.entreprise_defaut_id ?? null;
	return nomEntreprise(t.entreprise_id ?? null) || nomEntreprise(defaut) || nomClient(t.client_id ?? null);
}
