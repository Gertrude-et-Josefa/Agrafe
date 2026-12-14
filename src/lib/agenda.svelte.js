import { supabase } from '#lib/supabase.js';
import { auth } from '#lib/session.svelte.js';
import { nomClient, nomEntreprise } from '#lib/referentiel.svelte.js';

/**
 * Agenda Google : une chose à faire « mise à l'agenda » devient un événement sur la journée
 * de son échéance, dans le calendrier choisi dans Mon compte. Synchronisation d'Agrafe vers
 * Google seulement ; « ✓ » devant le titre quand la chose est faite.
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

/** @returns {Promise<string>} */
async function jeton() {
	try {
		const j = JSON.parse(sessionStorage.getItem(CLE_JETON) ?? 'null');
		if (j && j.expire > Date.now()) return j.valeur;
	} catch {
		/* stockage indisponible */
	}
	await chargerGoogle();
	const g = /** @type {any} */ (window).google;
	/** @type {string} */
	const valeur = await new Promise((ok, ko) => {
		const client = g.accounts.oauth2.initTokenClient({
			client_id: CLIENT_ID,
			scope: PORTEE,
			callback: (/** @type {any} */ r) => (r.error ? ko(new Error('Connexion à Google refusée.')) : ok(r.access_token)),
			error_callback: () => ko(new Error('Connexion à Google annulée.'))
		});
		client.requestAccessToken({ prompt: '' });
	});
	try {
		sessionStorage.setItem(CLE_JETON, JSON.stringify({ valeur, expire: Date.now() + 50 * 60 * 1000 }));
	} catch {
		/* stockage indisponible */
	}
	return valeur;
}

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

/** @param {string} jour AAAA-MM-JJ */
function lendemain(jour) {
	const d = new Date(jour + 'T12:00:00Z');
	d.setUTCDate(d.getUTCDate() + 1);
	return d.toISOString().slice(0, 10);
}

/** Contenu de l'événement pour une chose à faire @param {any} c */
export function evenement(c) {
	const jour = c.echeance ?? (c.created_at ?? new Date().toISOString()).slice(0, 10);
	const qui = c.client_id ? nomClient(c.client_id) : c.entreprise_id ? nomEntreprise(c.entreprise_id) : '';
	return {
		summary: `${c.fait_le ? '✓ ' : ''}${qui ? qui + ' : ' : ''}${c.titre}`,
		start: { date: jour },
		end: { date: lendemain(jour) },
		status: 'confirmed',
		transparency: 'transparent'
	};
}

/** Met la chose à l'agenda (ou l'en retire) @param {any} c @param {boolean} oui */
export async function mettreAlAgenda(c, oui) {
	if (oui) {
		const cal = calendrierChoisi();
		if (!cal) throw new Error('Choisissez un calendrier dans Mon compte.');
		const e = await appel(`/calendars/${encodeURIComponent(cal.id)}/events`, { method: 'POST', body: JSON.stringify(evenement(c)) });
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
		else await appel(chemin, { method: 'PATCH', body: JSON.stringify(evenement(c)) });
	} catch (/** @type {any} */ e) {
		if (e.statut === 404 || e.statut === 410) {
			if (c.deleted_at) return;
			// Événement effacé dans Google : on le recrée
			const n = await appel(`/calendars/${encodeURIComponent(c.agenda_calendrier)}/events`, { method: 'POST', body: JSON.stringify(evenement(c)) }).catch(() => null);
			if (n) {
				c.agenda_evenement = n.id;
				await supabase.from('choses_a_faire').update({ agenda_evenement: n.id }).eq('id', c.id);
				return;
			}
		}
		agenda.erreur = `Agenda Google non mis à jour : ${e.message}`;
	}
}
