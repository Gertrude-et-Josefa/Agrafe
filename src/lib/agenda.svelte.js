import { supabase } from '#lib/supabase.js';
import { auth } from '#lib/session.svelte.js';
import { nomClient, nomEntreprise } from '#lib/referentiel.svelte.js';

/**
 * Agenda Google : une chose à faire « mise à l'agenda » devient un rendez-vous d'une heure le jour
 * de son échéance (aujourd'hui sinon), sur le premier créneau libre à partir de 9 h, de 9 h à 12 h
 * puis de 14 h à 17 h, en tenant compte des événements de tous les calendriers de la personne ;
 * jour suivant (hors week-end) si la journée est pleine. Calendrier choisi dans Mon compte.
 * Synchronisation d'Agrafe vers Google seulement ; « ✓ » devant le titre quand la chose est faite.
 * Aucun secret : jeton Google de courte durée obtenu dans le navigateur, gardé pour la session.
 */

const CLIENT_ID = import.meta.env.VITE_GOOGLE_CLIENT_ID ?? '';
const PORTEE = 'https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.calendarlist.readonly';
const API = 'https://www.googleapis.com/calendar/v3';
const CLE_JETON = 'agrafe-jeton-agenda';

export const agendaDisponible = () => !!CLIENT_ID;

/** Calendrier choisi par l'utilisateur connecté @returns {{ id: string, nom: string } | null} */
export const calendrierChoisi = () => auth.session?.user?.user_metadata?.agenda ?? null;

export const agenda = $state({ /** @type {string} */ erreur: '' });

/** @type {Promise<void> | null} */
let script = null;
function chargerGoogle() {
	script ??= new Promise((ok, ko) => {
		const s = document.createElement('script');
		s.src = 'https://accounts.google.com/gsi/client';
		s.async = true;
		s.onload = () => ok();
		s.onerror = () => ko(new Error('Google Agenda est injoignable.'));
		document.head.appendChild(s);
	});
	return script;
}

/** Jeton encore valable (50 minutes) @returns {string | null} */
function jetonEnMemoire() {
	try {
		const j = JSON.parse(sessionStorage.getItem(CLE_JETON) ?? 'null');
		if (j && j.expire > Date.now()) return j.valeur;
	} catch {
		/* stockage indisponible */
	}
	return null;
}

/** Demande en cours à Google @type {Promise<string> | null} */
let demande = null;

/** Ouvre la fenêtre Google. Safari ne l'autorise que pendant un clic : la page charge Google à l'avance
 * et preparerAgenda() la déclenche au moment du clic. @returns {Promise<string>} */
function demanderJeton() {
	const g = /** @type {any} */ (window).google;
	demande = new Promise((ok, ko) => {
		const client = g.accounts.oauth2.initTokenClient({
			client_id: CLIENT_ID,
			scope: PORTEE,
			callback: (/** @type {any} */ r) => (r.error ? ko(lisible('Connexion à Google refusée.')) : ok(r.access_token)),
			error_callback: (/** @type {any} */ r) =>
				ko(lisible(r?.type === 'popup_failed_to_open' ? "Le navigateur a bloqué la fenêtre Google : autorisez les fenêtres pour Agrafe, puis recochez « Mettre à l'agenda »." : 'Connexion à Google annulée.'))
		});
		client.requestAccessToken({ prompt: '' });
	}).then((valeur) => {
		try {
			sessionStorage.setItem(CLE_JETON, JSON.stringify({ valeur, expire: Date.now() + 50 * 60 * 1000 }));
		} catch {
			/* stockage indisponible */
		}
		return valeur;
	});
	demande.finally(() => (demande = null)).catch(() => {});
	return demande;
}

/** Message affiché tel quel à l'écran @param {string} m */
function lisible(m) {
	const e = new Error(m);
	/** @type {any} */ (e).lisible = true;
	return e;
}

/** À appeler pendant le clic (case « Mettre à l'agenda ») : obtient le jeton si besoin, sans attendre */
export function preparerAgenda() {
	if (!CLIENT_ID || jetonEnMemoire() || demande) return;
	if (/** @type {any} */ (window).google?.accounts?.oauth2) demanderJeton().catch(() => {});
	else chargerGoogle().catch(() => {});
}

/** @returns {Promise<string>} */
async function jeton() {
	const j = jetonEnMemoire();
	if (j) return j;
	if (demande) return demande;
	await chargerGoogle();
	return demanderJeton();
}

// Google chargé dès que la page s'ouvre, pour que la fenêtre puisse s'ouvrir au moment du clic
if (typeof window !== 'undefined' && CLIENT_ID) setTimeout(() => chargerGoogle().catch(() => {}), 1500);

/** @param {string} chemin @param {RequestInit} [options] */
async function appel(chemin, options = {}) {
	const r = await fetch(API + chemin, {
		...options,
		headers: { Authorization: `Bearer ${await jeton()}`, 'Content-Type': 'application/json' }
	});
	if (r.status === 401) {
		try {
			sessionStorage.removeItem(CLE_JETON);
		} catch {
			/* stockage indisponible */
		}
	}
	if (!r.ok) {
		const e = /** @type {any} */ (new Error(r.status === 404 || r.status === 410 ? 'Événement introuvable dans Google Agenda.' : 'Google Agenda a refusé la demande.'));
		e.statut = r.status;
		throw e;
	}
	return r.status === 204 ? null : r.json();
}

/** Calendriers où l'utilisateur peut écrire @returns {Promise<{ id: string, nom: string }[]>} */
export async function listerCalendriers() {
	const d = await appel('/users/me/calendarList?minAccessRole=writer');
	return (d.items ?? [])
		.map((/** @type {any} */ c) => ({ id: c.id, nom: c.summaryOverride ?? c.summary, principal: !!c.primary }))
		.sort((/** @type {any} */ a, /** @type {any} */ b) => Number(b.principal) - Number(a.principal) || a.nom.localeCompare(b.nom));
}

/** @param {{ id: string, nom: string } | null} calendrier */
export async function choisirCalendrier(calendrier) {
	const { data, error } = await supabase.auth.updateUser({ data: { agenda: calendrier } });
	if (error) throw error;
	if (auth.session && data.user) auth.session.user = data.user;
}

const HEURES = [9, 10, 11, 14, 15, 16];
const FUSEAU = Intl.DateTimeFormat().resolvedOptions().timeZone || 'Europe/Paris';

/** @param {Date} d */
const jourLocal = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

/** Calendriers de la personne (ceux où elle peut écrire), pour repérer les créneaux occupés */
/** @type {string[] | null} */
let sesCalendriers = null;

/**
 * Premier créneau d'une heure libre à partir du jour donné
 * @param {string} jour AAAA-MM-JJ @param {string} [ignorer] événement à ne pas compter (celui qu'on déplace)
 */
export async function creneau(jour, ignorer) {
	sesCalendriers ??= (await listerCalendriers()).map((c) => c.id);
	const maintenant = new Date();
	let d = new Date(`${jour < jourLocal(maintenant) ? jourLocal(maintenant) : jour}T00:00:00`);
	for (let essai = 0; essai < 60; essai++, d.setDate(d.getDate() + 1)) {
		if (d.getDay() === 0 || d.getDay() === 6) continue;
		const debutJour = new Date(d);
		const finJour = new Date(d);
		finJour.setDate(finJour.getDate() + 1);
		/** @type {[number, number][]} */
		const occupe = [];
		for (const id of sesCalendriers) {
			const r = await appel(
				`/calendars/${encodeURIComponent(id)}/events?singleEvents=true&maxResults=250&timeMin=${encodeURIComponent(debutJour.toISOString())}&timeMax=${encodeURIComponent(finJour.toISOString())}`
			).catch(() => ({ items: [] }));
			for (const e of r.items ?? []) {
				if (e.id === ignorer || e.status === 'cancelled' || e.transparency === 'transparent' || !e.start?.dateTime) continue;
				if ((e.attendees ?? []).some((/** @type {any} */ a) => a.self && a.responseStatus === 'declined')) continue;
				occupe.push([new Date(e.start.dateTime).getTime(), new Date(e.end.dateTime).getTime()]);
			}
		}
		for (const h of HEURES) {
			const debut = new Date(d);
			debut.setHours(h, 0, 0, 0);
			const fin = debut.getTime() + 3600 * 1000;
			if (debut <= maintenant) continue;
			if (occupe.some(([a, b]) => a < fin && b > debut.getTime())) continue;
			const iso = (/** @type {number} */ x) => `${jourLocal(new Date(x))}T${String(new Date(x).getHours()).padStart(2, '0')}:00:00`;
			return { start: { dateTime: iso(debut.getTime()), timeZone: FUSEAU }, end: { dateTime: iso(fin), timeZone: FUSEAU } };
		}
	}
	throw new Error('Aucun créneau libre trouvé dans les semaines à venir.');
}

/** Titre de l'événement pour une chose à faire @param {any} c */
function titre(c) {
	const qui = c.client_id ? nomClient(c.client_id) : c.entreprise_id ? nomEntreprise(c.entreprise_id) : '';
	return `${c.fait_le ? '✓ ' : ''}${qui ? qui + ' : ' : ''}${c.titre}`;
}

/** Contenu complet de l'événement, avec le créneau @param {any} c @param {string} [ignorer] */
export async function evenement(c, ignorer) {
	const jour = c.echeance ?? jourLocal(new Date());
	return { summary: titre(c), ...(await creneau(jour, ignorer)), status: 'confirmed', transparency: 'opaque' };
}

/** Met la chose à l'agenda (ou l'en retire) @param {any} c @param {boolean} oui */
export async function mettreAlAgenda(c, oui) {
	if (oui) {
		const cal = calendrierChoisi();
		if (!cal) throw new Error('Choisissez un calendrier dans Mon compte.');
		const e = await appel(`/calendars/${encodeURIComponent(cal.id)}/events`, { method: 'POST', body: JSON.stringify(await evenement(c)) });
		return { agenda_evenement: e.id, agenda_calendrier: cal.id, agenda_par: auth.session?.user?.id ?? null };
	}
	if (c.agenda_evenement && c.agenda_par === auth.session?.user?.id) {
		await appel(`/calendars/${encodeURIComponent(c.agenda_calendrier)}/events/${encodeURIComponent(c.agenda_evenement)}`, { method: 'DELETE' }).catch((e) => {
			if (e.statut !== 404 && e.statut !== 410) throw e;
		});
	}
	return { agenda_evenement: null, agenda_calendrier: null, agenda_par: null };
}

const CHAMPS = ['titre', 'echeance', 'fait_le', 'client_id', 'entreprise_id', 'deleted_at'];

/**
 * Après une modification d'une chose à l'agenda : met l'événement à jour.
 * Seule la personne qui l'a mise à l'agenda peut écrire dans son calendrier.
 * @param {any} c chose déjà modifiée @param {Record<string, any>} valeurs
 */
export async function suivreAgenda(c, valeurs) {
	if (!c?.agenda_evenement || c.agenda_par !== auth.session?.user?.id) return;
	if (!Object.keys(valeurs).some((k) => CHAMPS.includes(k))) return;
	const chemin = `/calendars/${encodeURIComponent(c.agenda_calendrier)}/events/${encodeURIComponent(c.agenda_evenement)}`;
	agenda.erreur = '';
	try {
		if (c.deleted_at) await appel(chemin, { method: 'DELETE' });
		else if ('echeance' in valeurs) await appel(chemin, { method: 'PATCH', body: JSON.stringify(await evenement(c, c.agenda_evenement)) });
		else await appel(chemin, { method: 'PATCH', body: JSON.stringify({ summary: titre(c), status: 'confirmed' }) });
	} catch (/** @type {any} */ e) {
		if (e.statut === 404 || e.statut === 410) {
			if (c.deleted_at) return;
			// Événement effacé dans Google : on le recrée
			const n = await appel(`/calendars/${encodeURIComponent(c.agenda_calendrier)}/events`, { method: 'POST', body: JSON.stringify(await evenement(c)) }).catch(() => null);
			if (n) {
				c.agenda_evenement = n.id;
				await supabase.from('choses_a_faire').update({ agenda_evenement: n.id }).eq('id', c.id);
				return;
			}
		}
		agenda.erreur = `Agenda Google non mis à jour : ${e.message}`;
	}
}
