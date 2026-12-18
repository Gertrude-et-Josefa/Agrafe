import { supabase } from '#lib/supabase.js';
import { suivreAgenda } from '#lib/agenda.svelte.js';
import { ref, nomClient } from '#lib/referentiel.svelte.js';
import { taches, creerTache, creerChose } from '#lib/taches.svelte.js';
import { auth } from '#lib/session.svelte.js';
import { ajouterLien, chargerLiens } from '#lib/liens.svelte.js';

/**
 * Module Suivi : notes privées et messages au client, par entreprise.
 * « /tâche » relie la note à une tâche (elle devient une case à cocher de la tâche),
 * « //texte » crée une chose à faire.
 */
export const suivi = $state({
	/** entrées par entreprise (chargées à la demande) @type {Record<string, any[]>} */
	parEntreprise: {},
	/** non lues, pour l'Accueil @type {any[]} */
	nonLus: [],
	/** entrées reliées à une tâche @type {Record<string, any[]>} */
	parTache: {},
	/** notes déposées sur une chose à faire @type {Record<string, any[]>} */
	parChose: {},
	/** @type {any[]} */ fichiers: [],
	/** @type {Record<string, string>} */ membres: {},
	disponible: true,
	/** @type {string | null} */ espaceId: null
});

/** @param {string | null} espaceId */
export async function chargerSuivi(espaceId) {
	if (!espaceId) return;
	suivi.espaceId = espaceId;
	const [n, m] = await Promise.all([
		supabase.from('suivi').select('*').eq('espace_id', espaceId).is('deleted_at', null).is('lu_le', null).order('created_at', { ascending: false }).limit(50),
		supabase.rpc('membres_de', { p_espace: espaceId })
	]);
	if (n.error) {
		suivi.disponible = false;
		return;
	}
	suivi.disponible = true;
	// Ce que j'ai écrit moi-même n'est jamais « à lire » pour moi
	const moi = auth.session?.user?.id;
	suivi.nonLus = (n.data ?? []).filter((/** @type {any} */ e) => !moi || e.created_by !== moi);
	suivi.membres = Object.fromEntries((m.data ?? []).map((/** @type {any} */ x) => [x.user_id, x.nom]));
}

/** @param {string} entrepriseId */
export async function chargerEntreprise(entrepriseId) {
	const { data, error } = await supabase
		.from('suivi')
		.select('*')
		.eq('entreprise_id', entrepriseId)
		.is('deleted_at', null)
		.order('date_suivi', { ascending: false })
		.order('created_at', { ascending: false });
	if (error) throw error;
	suivi.parEntreprise[entrepriseId] = data ?? [];
	const ids = (data ?? []).map((x) => x.id);
	if (ids.length) {
		await chargerLiens('suivi_id', ids);
		const f = await supabase.from('fichiers').select('*').in('suivi_id', ids).is('deleted_at', null);
		if (!f.error) suivi.fichiers = [...suivi.fichiers.filter((x) => !ids.includes(x.suivi_id)), ...(f.data ?? [])];
	}
}

/** Pièces jointes d'une liste de notes @param {string[]} ids */
async function chargerFichiers(ids) {
	if (!ids.length) return;
	const f = await supabase.from('fichiers').select('*').in('suivi_id', ids).is('deleted_at', null);
	if (!f.error) suivi.fichiers = [...suivi.fichiers.filter((x) => !ids.includes(x.suivi_id)), ...(f.data ?? [])];
}

/** Notes déposées sur une chose à faire @param {string} choseId */
export async function chargerParChose(choseId) {
	const { data, error } = await supabase.from('suivi').select('*').eq('chose_note_id', choseId).is('deleted_at', null).order('created_at');
	if (error) return; // base pas encore à jour (migration 38)
	suivi.parChose[choseId] = data ?? [];
	await chargerFichiers((data ?? []).map((x) => x.id));
}

/** Adresses temporaires des images, gardées une demi-heure @type {Record<string, { url: string, expire: number }>} */
const adresses = {};
/** Adresse d'affichage d'une image jointe @param {any} f @returns {Promise<string>} */
export async function adresseImage(f) {
	const a = adresses[f.id];
	if (a && a.expire > Date.now()) return a.url;
	const { data, error } = await supabase.storage.from('fichiers').createSignedUrl(f.chemin, 3600);
	if (error) throw error;
	adresses[f.id] = { url: data.signedUrl, expire: Date.now() + 30 * 60 * 1000 };
	return data.signedUrl;
}

/** Notes reliées à une tâche @param {string} tacheId */
export async function chargerParTache(tacheId) {
	const { data, error } = await supabase.from('suivi').select('*').eq('tache_id', tacheId).is('deleted_at', null).order('created_at');
	if (error) return;
	suivi.parTache[tacheId] = data ?? [];
	await chargerFichiers((data ?? []).map((x) => x.id));
}

export const fichiersDuSuivi = (/** @type {string} */ id) => suivi.fichiers.filter((f) => f.suivi_id === id);

/** Nom de l'auteur @param {any} e */
export function auteur(e) {
	if (e.cote === 'client') return nomClient(e.client_id) || 'Client';
	if (e.created_by === auth.session?.user?.id) return 'Moi';
	return suivi.membres[e.created_by] ?? '';
}

// ---------------------------------------------------------------- texte

/**
 * Sépare le texte saisi : les « //chose » deviennent des choses à faire,
 * les lignes « /- point » des cases à cocher, le reste forme la note.
 * @param {string} texte @returns {{ note: string, choses: string[], cases: string[] }}
 */
export function analyser(texte) {
	/** @type {string[]} */
	const choses = [];
	/** @type {string[]} */
	const cases = [];
	const lignes = texte.split('\n').flatMap((l) => {
		// « /- point » (ou « [] point ») : case à cocher de la tâche
		const c = l.match(/^\s*(?:\/-|\[\s?\])\s*(.*)$/);
		if (c) {
			if (c[1].trim()) cases.push(c[1].trim());
			return [];
		}
		const i = l.search(/(^|\s)\/\//);
		if (i < 0) return l;
		const debut = l[i] === '/' ? i : i + 1;
		const chose = l.slice(debut + 2).trim();
		if (chose) choses.push(chose);
		return [l.slice(0, debut).trimEnd()];
	});
	return { note: lignes.join('\n').trim(), choses, cases };
}

/**
 * Durée mentionnée dans une note (« 1h30 », « 45 min », « 2 h ») en minutes.
 * @param {string} texte @returns {number | null}
 */
export function dureeMentionnee(texte) {
	const h = texte.match(/(?:^|\s)(\d{1,2})\s?h\s?(\d{1,2})?(?:\s?min)?(?=\s|[.,;!?]|$)/i);
	if (h) return Number(h[1]) * 60 + Number(h[2] ?? 0);
	const m = texte.match(/(?:^|\s)(\d{1,3})\s?(?:min|mn|minutes?)(?=\s|[.,;!?]|$)/i);
	if (m) return Number(m[1]);
	return null;
}

/** Téléphone pour WhatsApp : celui de l'entreprise, sinon du client @param {string | null} entrepriseId */
export function telephoneWhatsApp(entrepriseId) {
	const e = ref.entreprises.find((x) => x.id === entrepriseId);
	const brut = e?.telephone || ref.clients.find((c) => c.id === e?.client_id)?.telephone || '';
	let n = String(brut).replace(/[^\d+]/g, '');
	if (n.startsWith('+')) n = n.slice(1);
	else if (n.startsWith('00')) n = n.slice(2);
	else if (n.startsWith('0')) n = '33' + n.slice(1);
	return n;
}

/** Ouvre WhatsApp avec le message, dans la fenêtre réservée au moment du clic s'il y en a une (Safari)
 * @param {string | null} entrepriseId @param {string} texte @param {Window | null} [fenetre] */
export function ouvrirWhatsApp(entrepriseId, texte, fenetre = null) {
	const tel = telephoneWhatsApp(entrepriseId);
	const msg = `Voici ce que je viens de noter dans Agrafe :\n${texte}`;
	const adresse = `https://wa.me/${tel}?text=${encodeURIComponent(msg)}`;
	navigator.clipboard?.writeText(msg).catch(() => {});
	if (fenetre && !fenetre.closed) {
		try {
			fenetre.opener = null;
		} catch {
			// sans importance
		}
		fenetre.location.href = adresse;
		return;
	}
	if (!window.open(adresse, '_blank', 'noopener')) location.href = adresse;
}

// ---------------------------------------------------------------- écriture

/**
 * Dépose une note ou un message.
 * @param {{ entrepriseId: string | null, clientId?: string | null, chose?: { id: string } | null, type: 'note' | 'message', texte: string, date?: string, tache?: { id?: string, nouvelle?: string } | null, fichiers?: File[], liens?: { nom: string, url: string, source: string, dossier: boolean }[], whatsapp?: boolean, fenetre?: Window | null }} p
 */
export async function deposer(p) {
	const espace = suivi.espaceId ?? taches.espaceId;
	const ent = p.entrepriseId ? ref.entreprises.find((e) => e.id === p.entrepriseId) : null;
	const clientId = ent?.client_id ?? p.clientId ?? null;
	const { note, choses, cases } = analyser(p.texte);
	/** @type {any[]} */
	const crees = [];

	let tacheId = p.tache?.id ?? null;
	if (!tacheId && p.tache?.nouvelle) {
		const t = await creerTache({ nom: p.tache.nouvelle, entreprise_id: p.entrepriseId, client_id: clientId });
		tacheId = t.id;
	}

	/** @param {Record<string, any>} v */
	const inserer = async (v) => {
		const { data, error } = await supabase
			.from('suivi')
			.insert({
				espace_id: espace,
				client_id: clientId,
				entreprise_id: p.entrepriseId ?? null,
				type: p.type,
				date_suivi: p.date || undefined,
				whatsapp: !!p.whatsapp,
				// mes propres notes sont lues d'office ; mes messages restent visibles sur l'Accueil
				lu_le: p.type === 'note' ? new Date().toISOString() : null,
				...v
			})
			.select()
			.single();
		if (error) throw error;
		crees.push(data);
		return data;
	};

	// sans tâche, une case à cocher devient une chose à faire
	if (!tacheId) choses.push(...cases.splice(0));

	let principale = null;
	if (note || p.fichiers?.length || p.liens?.length || (tacheId && !cases.length))
		principale = await inserer({ texte: note, tache_id: tacheId, ...(p.chose ? { chose_note_id: p.chose.id } : {}) });
	for (const texte of cases) await inserer({ texte, tache_id: tacheId, a_cocher: true, type: 'note', lu_le: new Date().toISOString(), whatsapp: false });
	for (const titre of choses) {
		const c = await creerChose({ titre, entreprise_id: p.entrepriseId ?? null, client_id: clientId });
		await inserer({ texte: titre, chose_id: c.id, type: 'note', lu_le: new Date().toISOString(), whatsapp: false });
	}
	if (principale && p.fichiers?.length) for (const f of p.fichiers) await joindre(principale, f);
	if (principale && p.liens?.length) for (const l of p.liens) await ajouterLien(principale.espace_id, { ...l, suivi_id: principale.id });

	if (p.entrepriseId)
		suivi.parEntreprise[p.entrepriseId] = [...crees, ...(suivi.parEntreprise[p.entrepriseId] ?? [])].sort(
			(a, b) => b.date_suivi.localeCompare(a.date_suivi) || b.created_at.localeCompare(a.created_at)
		);
	const choseId = p.chose?.id;
	if (choseId) suivi.parChose[choseId] = [...(suivi.parChose[choseId] ?? []), ...crees.filter((x) => x.chose_note_id === choseId)];
	suivi.nonLus = [...crees.filter((x) => !x.lu_le && x.created_by !== auth.session?.user?.id), ...suivi.nonLus];
	if (tacheId) suivi.parTache[tacheId] = [...(suivi.parTache[tacheId] ?? []), ...crees.filter((x) => x.tache_id === tacheId)];
	if (p.whatsapp && p.type === 'message' && (note || p.liens?.length))
		ouvrirWhatsApp(p.entrepriseId, [note, ...(p.liens ?? []).map((l) => `${l.nom} : ${l.url}`)].filter(Boolean).join('\n'), p.fenetre);
	else if (p.fenetre && !p.fenetre.closed) p.fenetre.close();
	return { principale, note, choses };
}

/** @param {any} e @param {File} fichier */
async function joindre(e, fichier) {
	const id = crypto.randomUUID();
	const propre = fichier.name.replace(/[^\w.\-]+/g, '_');
	const chemin = `${e.espace_id}/${id}/${propre}`;
	const { error } = await supabase.storage.from('fichiers').upload(chemin, fichier, { contentType: fichier.type || undefined });
	if (error) throw error;
	const { data, error: e2 } = await supabase
		.from('fichiers')
		.insert({ espace_id: e.espace_id, chemin, nom: fichier.name, taille: fichier.size, type: fichier.type || null, suivi_id: e.id })
		.select()
		.single();
	if (e2) throw e2;
	suivi.fichiers = [...suivi.fichiers, data];
}

/** @param {any} e @param {Record<string, any>} valeurs */
export async function modifierSuivi(e, valeurs) {
	const { error } = await supabase.from('suivi').update(valeurs).eq('id', e.id);
	if (error) throw error;
	Object.assign(e, valeurs);
	for (const liste of [...Object.values(suivi.parEntreprise), ...Object.values(suivi.parTache), ...Object.values(suivi.parChose), suivi.nonLus]) {
		const x = liste.find((y) => y.id === e.id);
		if (x && x !== e) Object.assign(x, valeurs);
	}
	if ('deleted_at' in valeurs || 'lu_le' in valeurs) suivi.nonLus = suivi.nonLus.filter((x) => !x.deleted_at && !x.lu_le);
	if ('deleted_at' in valeurs) {
		for (const k of Object.keys(suivi.parEntreprise)) suivi.parEntreprise[k] = suivi.parEntreprise[k].filter((x) => !x.deleted_at);
		for (const k of Object.keys(suivi.parTache)) suivi.parTache[k] = suivi.parTache[k].filter((x) => !x.deleted_at);
		for (const k of Object.keys(suivi.parChose)) suivi.parChose[k] = suivi.parChose[k].filter((x) => !x.deleted_at);
	}
}

/** Coche une case (note reliée à une tâche, ou chose à faire) @param {any} e @param {boolean} coche */
export async function cocher(e, coche) {
	if (e.chose_id) {
		const { error } = await supabase.from('choses_a_faire').update({ fait_le: coche ? new Date().toISOString() : null }).eq('id', e.chose_id);
		if (error) throw error;
		const c = taches.choses.find((x) => x.id === e.chose_id);
		if (c) {
			c.fait_le = coche ? new Date().toISOString() : null;
			suivreAgenda(c, { fait_le: c.fait_le });
		}
	}
	await modifierSuivi(e, { coche });
}

/** Ajoute un temps de la durée mentionnée dans la note @param {any} e @param {number} minutes */
export async function ajouterTempsDepuisNote(e, minutes) {
	const fin = new Date();
	const debut = new Date(fin.getTime() - minutes * 60_000);
	const { error } = await supabase.from('temps').insert({
		espace_id: e.espace_id,
		client_id: e.client_id,
		entreprise_id: e.entreprise_id,
		tache_id: e.tache_id,
		debut: debut.toISOString(),
		fin: fin.toISOString(),
		note: e.texte.slice(0, 200)
	});
	if (error) throw error;
}

/** @param {any} f */
export async function ouvrirPieceJointe(f) {
	const { data, error } = await supabase.storage.from('fichiers').createSignedUrl(f.chemin, 300);
	if (error) throw error;
	window.open(data.signedUrl, '_blank', 'noopener');
}
