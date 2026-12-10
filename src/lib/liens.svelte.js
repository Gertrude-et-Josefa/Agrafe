import { supabase } from '#lib/supabase.js';

/**
 * Liens vers des fichiers ou dossiers externes (Drive, Excel en ligne…),
 * joints à une note, un message ou une tâche. Agrafe ne garde que le nom et l'adresse.
 */
export const liens = $state({
	/** @type {any[]} */ liste: []
});

export const liensDuSuivi = (/** @type {string} */ id) => liens.liste.filter((l) => l.suivi_id === id);
export const liensDeLaTache = (/** @type {string} */ id) => liens.liste.filter((l) => l.tache_id === id);

/** @param {'suivi_id' | 'tache_id'} colonne @param {string[]} ids */
export async function chargerLiens(colonne, ids) {
	if (!ids.length) return;
	const { data, error } = await supabase.from('liens').select('*').in(colonne, ids).is('deleted_at', null).order('created_at');
	if (error) return; // migration 15 pas encore passée : on n'affiche simplement rien
	liens.liste = [...liens.liste.filter((l) => !ids.includes(l[colonne])), ...(data ?? [])];
}

/**
 * @param {string} espaceId
 * @param {{ nom: string, url: string, source?: string, dossier?: boolean, suivi_id?: string | null, tache_id?: string | null }} v
 */
export async function ajouterLien(espaceId, v) {
	const { data, error } = await supabase
		.from('liens')
		.insert({ espace_id: espaceId, nom: v.nom.trim(), url: v.url.trim(), source: v.source ?? 'lien', dossier: !!v.dossier, suivi_id: v.suivi_id ?? null, tache_id: v.tache_id ?? null })
		.select()
		.single();
	if (error) throw error;
	liens.liste = [...liens.liste, data];
	return data;
}

/** @param {any} l */
export async function retirerLien(l) {
	const { error } = await supabase.from('liens').update({ deleted_at: new Date().toISOString() }).eq('id', l.id);
	if (error) throw error;
	liens.liste = liens.liste.filter((x) => x.id !== l.id);
}

/** Adresse saisie → adresse web complète, ou null si ce n'en est pas une @param {string} texte */
export function adresseWeb(texte) {
	const t = texte.trim();
	if (!t) return null;
	const u = /^https?:\/\//i.test(t) ? t : /^[\w-]+(\.[\w-]+)+(\/|$)/.test(t) ? `https://${t}` : null;
	try {
		return u ? new URL(u).href : null;
	} catch {
		return null;
	}
}

/** Nom proposé à partir de l'adresse @param {string} url */
export function nomDepuisAdresse(url) {
	try {
		const u = new URL(url);
		if (/google\.com$/.test(u.hostname)) {
			if (u.pathname.includes('/spreadsheets/')) return 'Tableur Google';
			if (u.pathname.includes('/document/')) return 'Document Google';
			if (u.pathname.includes('/folders/')) return 'Dossier Drive';
			return 'Fichier Drive';
		}
		const dernier = decodeURIComponent(u.pathname.split('/').filter(Boolean).pop() ?? '');
		return dernier || u.hostname;
	} catch {
		return '';
	}
}

// ---------------------------------------------------------------- Google Drive (sélecteur)

const CLIENT_ID = import.meta.env.VITE_GOOGLE_CLIENT_ID ?? '';
const CLE_API = import.meta.env.VITE_GOOGLE_CLE_API ?? '';
const NUMERO_PROJET = import.meta.env.VITE_GOOGLE_NUMERO_PROJET ?? '';

/** Le bouton « Choisir dans Drive » n'apparaît que si Drive est configuré */
export const driveDisponible = () => !!(CLIENT_ID && CLE_API);

/** @type {Record<string, Promise<void>>} */
const scripts = {};
/** @param {string} src */
function charger(src) {
	scripts[src] ??= new Promise((ok, ko) => {
		const s = document.createElement('script');
		s.src = src;
		s.async = true;
		s.onload = () => ok();
		s.onerror = () => ko(new Error('Google Drive est injoignable.'));
		document.head.appendChild(s);
	});
	return scripts[src];
}

/** @type {string | null} */
let jeton = null;
let jetonExpire = 0;

/**
 * Ouvre le sélecteur Google Drive (fichiers et dossiers).
 * Agrafe n'obtient l'accès qu'aux éléments choisis (autorisation « drive.file »).
 * @returns {Promise<{ nom: string, url: string, dossier: boolean }[]>}
 */
export async function choisirDansDrive() {
	await Promise.all([charger('https://apis.google.com/js/api.js'), charger('https://accounts.google.com/gsi/client')]);
	const g = /** @type {any} */ (window).google;
	const gapi = /** @type {any} */ (window).gapi;
	await new Promise((ok) => gapi.load('picker', ok));

	if (!jeton || Date.now() > jetonExpire) {
		jeton = await new Promise((ok, ko) => {
			const client = g.accounts.oauth2.initTokenClient({
				client_id: CLIENT_ID,
				scope: 'https://www.googleapis.com/auth/drive.file',
				callback: (/** @type {any} */ r) => (r.error ? ko(new Error('Connexion à Google refusée.')) : ok(r.access_token)),
				error_callback: () => ko(new Error('Connexion à Google annulée.'))
			});
			client.requestAccessToken({ prompt: '' });
		});
		jetonExpire = Date.now() + 50 * 60 * 1000;
	}

	return new Promise((ok) => {
		const vue = new g.picker.DocsView().setIncludeFolders(true).setSelectFolderEnabled(true);
		const constructeur = new g.picker.PickerBuilder()
			.addView(vue)
			.enableFeature(g.picker.Feature.MULTISELECT_ENABLED)
			.enableFeature(g.picker.Feature.SUPPORT_DRIVES)
			.setLocale('fr')
			.setOAuthToken(jeton)
			.setDeveloperKey(CLE_API)
			.setCallback((/** @type {any} */ d) => {
				const action = d[g.picker.Response.ACTION];
				if (action === g.picker.Action.PICKED)
					ok(
						d[g.picker.Response.DOCUMENTS].map((/** @type {any} */ x) => ({
							nom: x[g.picker.Document.NAME],
							url: x[g.picker.Document.URL],
							dossier: x[g.picker.Document.MIME_TYPE] === 'application/vnd.google-apps.folder'
						}))
					);
				else if (action === g.picker.Action.CANCEL) ok([]);
			});
		if (NUMERO_PROJET) constructeur.setAppId(NUMERO_PROJET);
		constructeur.build().setVisible(true);
	});
}
