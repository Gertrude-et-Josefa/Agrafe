import { supabase } from '#lib/supabase.js';

/**
 * Module Fiches : fiches types (modèles), rubriques, champs et leurs choix,
 * contacts, organismes et liens, chargés une fois pour l'espace actif.
 */
export const fiches = $state({
	/** @type {any[]} */ types: [],
	/** @type {any[]} */ rubriques: [],
	/** @type {any[]} */ champs: [],
	/** @type {any[]} */ options: [],
	/** @type {any[]} */ contacts: [],
	/** @type {any[]} */ organismes: [],
	/** @type {any[]} */ liensEntreprises: [],
	/** @type {any[]} */ liensClients: [],
	/** e-mails des contacts (migration 56) @type {any[]} */ emails: [],
	emailsDisponibles: true,
	/** la base a-t-elle la migration 10 ? */
	disponible: true,
	pret: false,
	/** @type {string | null} */ espaceId: null
});

export const TYPES_CHAMPS = [
	{ valeur: 'texte', libelle: 'Texte' },
	{ valeur: 'texte_long', libelle: 'Texte long' },
	{ valeur: 'telephone', libelle: 'Téléphone' },
	{ valeur: 'email', libelle: 'E-mail' },
	{ valeur: 'lien', libelle: 'Lien' },
	{ valeur: 'adresse', libelle: 'Adresse' },
	{ valeur: 'nombre', libelle: 'Nombre' },
	{ valeur: 'date', libelle: 'Date' },
	{ valeur: 'liste', libelle: 'Liste' },
	{ valeur: 'choix_multiples', libelle: 'Choix multiples' }
];
/** @param {string} t */
export const libelleType = (t) => TYPES_CHAMPS.find((x) => x.valeur === t)?.libelle ?? t;
/** @param {string} t */
export const avecChoix = (t) => t === 'liste' || t === 'choix_multiples';

const parOrdre = (/** @type {any} */ a, /** @type {any} */ b) => a.ordre - b.ordre || a.created_at.localeCompare(b.created_at);

/** @param {string | null} espaceId */
export async function chargerFiches(espaceId) {
	if (!espaceId) return;
	fiches.espaceId = espaceId;
	const inst = await supabase.rpc('installer_fiches_types', { p_espace: espaceId });
	if (inst.error) {
		fiches.disponible = false;
		fiches.pret = true;
		return;
	}
	const sel = (/** @type {string} */ table) => supabase.from(table).select('*').eq('espace_id', espaceId);
	const [t, r, c, o, ct, org, le, lc] = await Promise.all([
		sel('fiches_types').is('deleted_at', null),
		sel('rubriques').is('deleted_at', null),
		sel('champs').is('deleted_at', null),
		sel('options_champs').is('deleted_at', null),
		sel('contacts').is('deleted_at', null).order('nom'),
		sel('organismes').is('deleted_at', null).order('nom'),
		sel('contacts_entreprises'),
		sel('contacts_clients')
	]);
	const em = await sel('contacts_emails').is('deleted_at', null).order('ordre');
	for (const res of [t, r, c, o, ct, org, le, lc]) if (res.error) throw res.error;
	fiches.types = (t.data ?? []).sort(parOrdre);
	fiches.rubriques = (r.data ?? []).sort(parOrdre);
	fiches.champs = (c.data ?? []).sort(parOrdre);
	fiches.options = (o.data ?? []).sort(parOrdre);
	fiches.contacts = ct.data ?? [];
	fiches.organismes = org.data ?? [];
	fiches.liensEntreprises = le.data ?? [];
	fiches.liensClients = lc.data ?? [];
	fiches.emailsDisponibles = !em.error;
	fiches.emails = em.data ?? [];
	fiches.disponible = true;
	fiches.pret = true;
}

/** E-mails d'un contact, dans l'ordre (sans la migration 56 : son e-mail unique) @param {any} c */
export function emailsDe(c) {
	if (!c) return [];
	if (!fiches.emailsDisponibles) return c.email ? [{ email: c.email, libelle: null }] : [];
	return fiches.emails.filter((e) => e.contact_id === c.id).sort((a, b) => a.ordre - b.ordre || a.created_at.localeCompare(b.created_at));
}

/** Contact « titulaire » d'un client : la personne de l'onglet Coordonnées @param {string} clientId */
export function titulaireDuClient(clientId) {
	const l = fiches.liensClients.find((x) => x.client_id === clientId && x.titulaire);
	return l ? (fiches.contacts.find((c) => c.id === l.contact_id) ?? null) : null;
}

/**
 * Enregistre la liste d'e-mails d'un contact : ajouts, modifications, retraits (corbeille), ordre.
 * @param {any} contact @param {{ id?: string, email: string, libelle?: string | null }[]} liste
 */
export async function enregistrerEmails(contact, liste) {
	if (!fiches.emailsDisponibles) {
		const premier = liste.find((x) => x.email?.trim())?.email.trim() ?? null;
		if (premier !== (contact.email ?? null)) await modifier('contacts', contact.id, { email: premier });
		return;
	}
	const propres = liste.filter((x) => (x.email ?? '').trim());
	const avant = emailsDe(contact);
	for (const a of avant) {
		if (!propres.some((x) => x.id === a.id)) {
			const { error } = await supabase.from('contacts_emails').update({ deleted_at: new Date().toISOString() }).eq('id', a.id);
			if (error) throw error;
			fiches.emails = fiches.emails.filter((x) => x.id !== a.id);
		}
	}
	for (const [ordre, x] of propres.entries()) {
		const email = x.email.trim();
		const libelle = x.libelle?.trim() || null;
		const a = x.id ? avant.find((y) => y.id === x.id) : null;
		if (a) {
			if (a.email !== email || (a.libelle ?? null) !== libelle || a.ordre !== ordre) {
				const valeurs = { email, libelle, ordre };
				const { error } = await supabase.from('contacts_emails').update(valeurs).eq('id', a.id);
				if (error) throw error;
				Object.assign(a, valeurs);
			}
		} else {
			const { data, error } = await supabase
				.from('contacts_emails')
				.insert({ espace_id: contact.espace_id ?? fiches.espaceId, contact_id: contact.id, email, libelle, ordre })
				.select()
				.single();
			if (error) throw error;
			x.id = data.id;
			fiches.emails = [...fiches.emails, data];
		}
	}
	// contacts.email suit le premier (recopié aussi par la base)
	contact.email = propres[0]?.email.trim() ?? null;
}

// ---------------------------------------------------------------- lecture

/** @param {'client' | 'entreprise'} cible */
export const typesDe = (cible) => fiches.types.filter((f) => f.cible === cible && !f.archived_at);
/** @param {'client' | 'entreprise'} cible */
export const typeParDefaut = (cible) => typesDe(cible).find((f) => f.par_defaut) ?? typesDe(cible)[0] ?? null;
/** Fiche type d'une entreprise (la sienne, sinon celle par défaut) @param {any} entreprise */
export const typeDeLEntreprise = (entreprise) =>
	fiches.types.find((f) => f.id === entreprise?.fiche_type_id && !f.deleted_at) ?? typeParDefaut('entreprise');
/** @param {string} ficheId */
export const rubriquesDe = (ficheId) => fiches.rubriques.filter((r) => r.fiche_type_id === ficheId);
/** @param {string} rubriqueId @param {boolean} [archives] */
export const champsDe = (rubriqueId, archives = false) =>
	fiches.champs.filter((c) => c.rubrique_id === rubriqueId && (archives || !c.archived_at));
/** @param {string} champId @param {boolean} [archives] */
export const optionsDe = (champId, archives = false) =>
	fiches.options.filter((o) => o.champ_id === champId && (archives || !o.archived_at));
/** @param {string | null} id */
export const libelleOption = (id) => fiches.options.find((o) => o.id === id)?.libelle ?? '';

/** Contacts directs d'une entreprise @param {string} entrepriseId */
export const contactsDeLEntreprise = (entrepriseId) =>
	fiches.contacts.filter((c) => !c.archived_at && fiches.liensEntreprises.some((l) => l.contact_id === c.id && l.entreprise_id === entrepriseId));
/** Entreprises d'un contact @param {string} contactId */
export const entreprisesDuContact = (contactId) => fiches.liensEntreprises.filter((l) => l.contact_id === contactId).map((l) => l.entreprise_id);
/** Clients liés à un contact du réseau @param {string} contactId */
export const clientsDuContact = (contactId) => fiches.liensClients.filter((l) => l.contact_id === contactId);
/** Contacts du réseau liés à un client @param {string} clientId */
export const reseauDuClient = (clientId) =>
	fiches.contacts.filter((c) => !c.archived_at && fiches.liensClients.some((l) => l.contact_id === c.id && l.client_id === clientId && !l.titulaire));
/** @param {any} c */
export const nomContact = (c) => [c?.prenom, c?.nom].filter(Boolean).join(' ');
/** @param {any} c */
export const initiales = (c) => ((c?.prenom?.[0] ?? '') + (c?.nom?.[0] ?? '')).toUpperCase();
/** @param {string | null} id */
export const nomOrganisme = (id) => fiches.organismes.find((o) => o.id === id)?.nom ?? '';

// ---------------------------------------------------------------- valeurs

/**
 * Valeurs des champs personnalisés pour une ou plusieurs fiches.
 * @param {string[]} cibles @returns {Promise<Record<string, Record<string, any>>>} cible → champ → valeur
 */
export async function chargerValeurs(cibles) {
	/** @type {Record<string, Record<string, any>>} */
	const res = {};
	for (const id of cibles) res[id] = {};
	if (!cibles.length) return res;
	const { data, error } = await supabase.from('valeurs_champs').select('champ_id, cible_id, valeur').in('cible_id', cibles);
	if (error) throw error;
	for (const v of data ?? []) res[v.cible_id][v.champ_id] = v.valeur;
	return res;
}

/** @param {any} champ @param {string} cibleId @param {any} valeur */
export async function enregistrerValeur(champ, cibleId, valeur) {
	const vide = valeur === '' || valeur === undefined || (Array.isArray(valeur) && !valeur.length);
	const { error } = await supabase
		.from('valeurs_champs')
		.upsert({ champ_id: champ.id, cible_id: cibleId, espace_id: fiches.espaceId, valeur: vide ? null : valeur });
	if (error) throw error;
}

// ---------------------------------------------------------------- écriture

/** @param {string} table @param {Record<string, any>} valeurs */
async function inserer(table, valeurs) {
	const { data, error } = await supabase
		.from(table)
		.insert({ ...valeurs, espace_id: fiches.espaceId })
		.select()
		.single();
	if (error) throw error;
	return data;
}

/** @param {string} table @param {string} id @param {Record<string, any>} valeurs */
export async function modifier(table, id, valeurs) {
	const { error } = await supabase.from(table).update(valeurs).eq('id', id);
	if (error) throw error;
	const liste = /** @type {any[]} */ (fiches[/** @type {'types'} */ (cleDe(table))]);
	const x = liste?.find((y) => y.id === id);
	if (x) Object.assign(x, valeurs);
}

/** @param {string} table */
function cleDe(table) {
	return { fiches_types: 'types', rubriques: 'rubriques', champs: 'champs', options_champs: 'options', contacts: 'contacts', organismes: 'organismes' }[table] ?? table;
}

/** Corbeille (30 jours) @param {string} table @param {string} id */
export async function mettreALaCorbeille(table, id) {
	const { error } = await supabase.from(table).update({ deleted_at: new Date().toISOString() }).eq('id', id);
	if (error) throw error;
	const cle = /** @type {'types'} */ (cleDe(table));
	fiches[cle] = fiches[cle].filter((x) => x.id !== id);
}

/** @param {'client' | 'entreprise'} cible @param {string} nom */
export async function creerFicheType(cible, nom) {
	const data = await inserer('fiches_types', { cible, nom: nom.trim(), ordre: fiches.types.length + 1 });
	fiches.types = [...fiches.types, data];
	return data;
}

/** @param {string} ficheId */
export async function dupliquerFicheType(ficheId) {
	const { data, error } = await supabase.rpc('dupliquer_fiche_type', { p_fiche: ficheId });
	if (error) throw error;
	await chargerFiches(fiches.espaceId);
	return /** @type {string} */ (data);
}

/** @param {string} ficheId */
export async function mettreParDefaut(ficheId) {
	const { error } = await supabase.rpc('fiche_type_par_defaut', { p_fiche: ficheId });
	if (error) throw error;
	const cible = fiches.types.find((f) => f.id === ficheId)?.cible;
	for (const f of fiches.types) if (f.cible === cible) f.par_defaut = f.id === ficheId;
}

/** @param {string} ficheId @param {string} nom */
export async function creerRubrique(ficheId, nom) {
	const data = await inserer('rubriques', { fiche_type_id: ficheId, nom: nom.trim(), ordre: rubriquesDe(ficheId).length + 1 });
	fiches.rubriques = [...fiches.rubriques, data];
	return data;
}

/**
 * Nouveau champ. Pour une liste, les choix d'un champ du même nom déjà créé
 * dans une autre fiche type sont repris d'office.
 * @param {string} rubriqueId @param {string} nom @param {string} type
 */
export async function creerChamp(rubriqueId, nom, type) {
	const data = await inserer('champs', { rubrique_id: rubriqueId, nom: nom.trim(), type, ordre: champsDe(rubriqueId, true).length + 1 });
	fiches.champs = [...fiches.champs, data];
	if (avecChoix(type)) {
		const homonyme = fiches.champs.find((c) => c.id !== data.id && avecChoix(c.type) && c.nom.trim().toLowerCase() === nom.trim().toLowerCase());
		if (homonyme) for (const o of optionsDe(homonyme.id)) await creerOption(data.id, o.libelle);
	}
	return data;
}

/** @param {string} champId @param {string} libelle */
export async function creerOption(champId, libelle) {
	const data = await inserer('options_champs', { champ_id: champId, libelle: libelle.trim(), ordre: optionsDe(champId, true).length + 1 });
	fiches.options = [...fiches.options, data];
	return data;
}

/**
 * Fiches (entreprises ou clients) où un choix est utilisé.
 * @param {any} option @returns {Promise<string[]>} ids des fiches
 */
export async function fichesUtilisantOption(option) {
	const { data, error } = await supabase.from('valeurs_champs').select('cible_id, valeur').eq('champ_id', option.champ_id);
	if (error) throw error;
	return (data ?? [])
		.filter((v) => v.valeur === option.id || (Array.isArray(v.valeur) && v.valeur.includes(option.id)))
		.map((v) => v.cible_id);
}

/** @param {string} optionId @param {{ cible_id: string, action: string, par?: string | null }[]} actions */
export async function retirerOption(optionId, actions) {
	const { data, error } = await supabase.rpc('retirer_option', { p_option: optionId, p_actions: actions });
	if (error) throw error;
	const o = fiches.options.find((x) => x.id === optionId);
	if (data === 'archive' && o) o.archived_at = new Date().toISOString();
	else fiches.options = fiches.options.filter((x) => x.id !== optionId);
	return data;
}

// ---------------------------------------------------------------- contacts

/** @param {Record<string, any>} valeurs @param {string[]} [entreprises] */
export async function creerContact(valeurs, entreprises = []) {
	const data = await inserer('contacts', valeurs);
	fiches.contacts = [...fiches.contacts, data].sort((a, b) => (a.nom || a.prenom || '').localeCompare(b.nom || b.prenom || '', 'fr'));
	for (const e of entreprises) await lierEntreprise(data.id, e);
	return data;
}

/** @param {string} contactId @param {string} entrepriseId */
export async function lierEntreprise(contactId, entrepriseId) {
	const { data, error } = await supabase
		.from('contacts_entreprises')
		.insert({ contact_id: contactId, entreprise_id: entrepriseId, espace_id: fiches.espaceId })
		.select()
		.single();
	if (error) throw error;
	fiches.liensEntreprises = [...fiches.liensEntreprises, data];
}

/** @param {string} contactId @param {string} entrepriseId */
export async function delierEntreprise(contactId, entrepriseId) {
	const { error } = await supabase.from('contacts_entreprises').delete().eq('contact_id', contactId).eq('entreprise_id', entrepriseId);
	if (error) throw error;
	fiches.liensEntreprises = fiches.liensEntreprises.filter((l) => !(l.contact_id === contactId && l.entreprise_id === entrepriseId));
}

/** @param {string} contactId @param {string} clientId @param {string} [contexte] */
export async function lierClient(contactId, clientId, contexte = '') {
	const { data, error } = await supabase
		.from('contacts_clients')
		.insert({ contact_id: contactId, client_id: clientId, espace_id: fiches.espaceId, contexte: contexte.trim() || null })
		.select()
		.single();
	if (error) throw error;
	fiches.liensClients = [...fiches.liensClients, data];
}

/** @param {string} contactId @param {string} clientId */
export async function delierClient(contactId, clientId) {
	const { error } = await supabase.from('contacts_clients').delete().eq('contact_id', contactId).eq('client_id', clientId);
	if (error) throw error;
	fiches.liensClients = fiches.liensClients.filter((l) => !(l.contact_id === contactId && l.client_id === clientId));
}

/** @param {string} nom */
export async function creerOrganisme(nom) {
	const data = await inserer('organismes', { nom: nom.trim() });
	fiches.organismes = [...fiches.organismes, data].sort((a, b) => a.nom.localeCompare(b.nom));
	return data;
}

/** Active ou désactive le pack viticole (sa fiche type est créée, ou archivée) @param {boolean} actif */
export async function activerPackViticole(actif) {
	const { error } = await supabase.rpc('activer_pack', { p_espace: fiches.espaceId, p_pack: 'viticole', p_actif: actif });
	if (error) throw error;
	await chargerFiches(fiches.espaceId);
}

// --- Partenaires proposés pour une chose à faire (migration 57) ---
// Valeur du choix : « pc:<id> » pour une personne du réseau, « po:<id> » pour un organisme.

/** Personnes du réseau et organismes, pour une liste déroulante */
export function optionsPartenaires() {
	const personnes = fiches.contacts
		.filter((c) => c.reseau && !c.archived_at && !c.deleted_at)
		.map((c) => ({ id: `pc:${c.id}`, libelle: [nomContact(c), nomOrganisme(c.organisme_id)].filter(Boolean).join(' · '), detail: 'Partenaire' }));
	const organismes = fiches.organismes.filter((o) => !o.archived_at && !o.deleted_at).map((o) => ({ id: `po:${o.id}`, libelle: o.nom, detail: 'Partenaire' }));
	return [...personnes, ...organismes].sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'));
}

/** « pc:… » / « po:… » → colonnes de la chose à faire @param {string} valeur */
export function colonnesPartenaire(valeur) {
	if (valeur.startsWith('pc:')) return { contact_id: valeur.slice(3), organisme_id: null };
	if (valeur.startsWith('po:')) return { contact_id: null, organisme_id: valeur.slice(3) };
	return null;
}

/** Nom du partenaire d'une chose à faire, ou '' @param {any} c */
export function partenaireDeChose(c) {
	if (c?.contact_id) {
		const ct = fiches.contacts.find((x) => x.id === c.contact_id);
		return ct ? nomContact(ct) : '';
	}
	if (c?.organisme_id) return nomOrganisme(c.organisme_id);
	return '';
}

/** Lien vers la fiche partenaire d'une chose à faire @param {any} c */
export const lienPartenaire = (c) => (c?.contact_id ? `/partenaires?contact=${c.contact_id}` : '/partenaires?onglet=organismes');
