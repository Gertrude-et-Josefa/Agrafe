import { supabase } from '#lib/supabase.js';
import { ref } from '#lib/referentiel.svelte.js';
import { demarrer } from '#lib/chrono.svelte.js';
import { versChampJour } from '#lib/duree.js';
import { suivreAgenda } from '#lib/agenda.svelte.js';

/**
 * Module Tâches : statuts, catalogue, assignations, tâches (occurrences),
 * choses à faire et justificatifs, chargés pour l'espace actif.
 */
export const taches = $state({
	/** @type {any[]} */ statuts: [],
	/** @type {any[]} */ catalogue: [],
	/** @type {any[]} */ assignations: [],
	/** @type {any[]} */ liste: [],
	/** @type {any[]} */ choses: [],
	/** @type {any[]} */ fichiers: [],
	/** @type {any[]} */ points: [],
	/** tâche ou chose à ouvrir dans son panneau (après « est faite ? ») @type {{ tache?: string, chose?: string } | null} */
	aOuvrir: null,
	/** @type {any[]} */ controles: [],
	/** la base connaît-elle la vérification (migration 24 passée) ? */
	verification: false,
	disponible: true,
	pret: false,
	/** @type {string | null} */ espaceId: null
});

const MOIS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

/** @param {string | null} espaceId */
export async function chargerTaches(espaceId) {
	if (!espaceId) return;
	taches.espaceId = espaceId;
	const gen = await supabase.rpc('generer_taches', { p_espace: espaceId });
	if (gen.error) {
		taches.disponible = false;
		taches.pret = true;
		return;
	}
	const depuis = new Date(Date.now() - 120 * 86400_000).toISOString();
	const sel = (/** @type {string} */ t) => supabase.from(t).select('*').eq('espace_id', espaceId).is('deleted_at', null);
	const [s, c, a, t, ch, f] = await Promise.all([
		sel('statuts_taches').order('ordre'),
		sel('taches_catalogue').order('nom'),
		sel('taches_assignees'),
		sel('taches').or(`fait_le.is.null,fait_le.gt.${depuis}`).order('echeance', { nullsFirst: false }),
		sel('choses_a_faire').or(`fait_le.is.null,fait_le.gt.${depuis}`).order('echeance', { nullsFirst: false }),
		sel('fichiers').not('tache_id', 'is', null)
	]);
	for (const r of [s, c, a, t, ch, f]) if (r.error) throw r.error;
	taches.statuts = s.data ?? [];
	taches.catalogue = c.data ?? [];
	taches.assignations = a.data ?? [];
	taches.liste = t.data ?? [];
	taches.choses = ch.data ?? [];
	taches.fichiers = f.data ?? [];
	taches.disponible = true;
	taches.pret = true;
	await chargerVerification();
}

/** Points de contrôle et cases cochées (migration 24) */
async function chargerVerification() {
	const espaceId = taches.espaceId;
	const [p, c] = await Promise.all([
		supabase.from('points_controle').select('*').eq('espace_id', espaceId).order('ordre'),
		supabase.from('controles_taches').select('*').eq('espace_id', espaceId)
	]);
	if (p.error || c.error) {
		taches.verification = false;
		return;
	}
	taches.points = p.data ?? [];
	taches.controles = c.data ?? [];
	taches.verification = true;
}

// ---------------------------------------------------------------- vérification

/** Points actifs d'une tâche du catalogue @param {string | null | undefined} catalogueId */
export const pointsDe = (catalogueId) => taches.points.filter((p) => p.catalogue_id === catalogueId && !p.deleted_at).sort((a, b) => a.ordre - b.ordre);

/** @param {string} tacheId @param {string} pointId */
export const estControle = (tacheId, pointId) => !!taches.controles.find((c) => c.tache_id === tacheId && c.point_id === pointId)?.coche;

/** Points affichés sur une tâche : ceux du catalogue, plus ceux retirés depuis mais déjà cochés ici @param {any} t */
export function pointsDeTache(t) {
	const c = taches.catalogue.find((x) => x.id === t.catalogue_id);
	if (!c?.verification) return [];
	return taches.points
		.filter((p) => p.catalogue_id === t.catalogue_id && (!p.deleted_at || estControle(t.id, p.id)))
		.sort((a, b) => a.ordre - b.ordre);
}

/** @param {any} t @param {any} point @param {boolean} coche */
export async function cocherControle(t, point, coche) {
	const existant = taches.controles.find((c) => c.tache_id === t.id && c.point_id === point.id);
	if (existant) {
		const { data, error } = await supabase.from('controles_taches').update({ coche }).eq('id', existant.id).select().single();
		if (error) throw error;
		taches.controles = taches.controles.map((c) => (c.id === existant.id ? data : c));
	} else {
		const data = await inserer('controles_taches', { tache_id: t.id, point_id: point.id, coche });
		taches.controles = [...taches.controles, data];
	}
}

/**
 * Enregistre la liste des points d'une tâche du catalogue (ajouts, libellés, ordre, retraits).
 * @param {string} catalogueId @param {{ id?: string, libelle: string }[]} liste
 */
export async function enregistrerPoints(catalogueId, liste) {
	const avant = pointsDe(catalogueId);
	const gardes = liste.filter((p) => p.libelle.trim());
	for (const [i, p] of gardes.entries()) {
		const ancien = p.id ? avant.find((a) => a.id === p.id) : null;
		if (ancien) {
			if (ancien.libelle !== p.libelle.trim() || ancien.ordre !== i) {
				const { error } = await supabase.from('points_controle').update({ libelle: p.libelle.trim(), ordre: i }).eq('id', ancien.id);
				if (error) throw error;
			}
		} else {
			await inserer('points_controle', { catalogue_id: catalogueId, libelle: p.libelle.trim(), ordre: i });
		}
	}
	const retires = avant.filter((a) => !gardes.some((p) => p.id === a.id));
	for (const r of retires) {
		const { error } = await supabase.from('points_controle').update({ deleted_at: new Date().toISOString() }).eq('id', r.id);
		if (error) throw error;
	}
	await chargerVerification();
}

// ---------------------------------------------------------------- lecture

/** @param {string | null} id */
export const statut = (id) => taches.statuts.find((s) => s.id === id) ?? null;
export const statutsActifs = () => taches.statuts.filter((s) => !s.archived_at);
/** @param {string} cle */
export const statutCle = (cle) => taches.statuts.find((s) => s.cle === cle && !s.archived_at) ?? null;
/** @param {string | null} id */
export const ficheCatalogue = (id) => taches.catalogue.find((c) => c.id === id) ?? null;

const aujourdhui = () => new Date(new Date().toDateString());
/** @param {string | null} d */
const date = (d) => (d ? new Date(`${d}T00:00:00`) : null);

/** La tâche est-elle faite ? @param {any} t */
export const estFaite = (t) => !!t.fait_le;
/** En retard : échéance passée et pas faite @param {any} t */
export const enRetard = (t) => !estFaite(t) && !!t.echeance && /** @type {Date} */ (date(t.echeance)) < aujourdhui();

/**
 * Statut affiché : Demande client, Provisoire, En retard, sinon le statut de la tâche.
 * @param {any} t @returns {{ libelle: string, ton: string }}
 */
export function statutAffiche(t) {
	if (t.demande_client) return { libelle: 'Demande client', ton: 'demande' };
	if (t.provisoire) return { libelle: 'Provisoire', ton: 'provisoire' };
	const s = statut(t.statut_id);
	if (enRetard(t) && (!s || s.cle === 'a_faire')) return { libelle: 'En retard', ton: 'retard' };
	return { libelle: s?.nom ?? 'À faire', ton: s?.cle ?? 'autre' };
}

/** Nom affiché, avec la période si le catalogue le demande (« DRM novembre ») @param {any} t */
export function libelleTache(t) {
	const c = ficheCatalogue(t.catalogue_id);
	const d = date(t.echeance);
	if (!c || !d || c.periode === 'aucune') return t.nom;
	const ref = new Date(d);
	if (c.periode === 'precedente') {
		if (c.frequence === 'annee') ref.setFullYear(ref.getFullYear() - 1);
		else ref.setMonth(ref.getMonth() - (c.frequence === 'mois' ? c.intervalle : 0));
	}
	if (c.frequence === 'annee') return `${t.nom} ${ref.getFullYear()}`;
	return `${t.nom} ${MOIS[ref.getMonth()].toLowerCase()}`;
}

/** Durée du forfait (minutes) ou null pour une tâche au temps réel @param {any} t */
export const forfait = (t) => {
	const c = ficheCatalogue(t.catalogue_id);
	return c?.comptage === 'forfait' ? c.duree_forfait_min : null;
};

/**
 * Tâches à montrer sur l'Accueil : les ponctuelles dès leur création, les récurrentes
 * quelques jours avant l'échéance (délai du catalogue) ; jamais les faites.
 */
export function tachesAccueil() {
	const auj = aujourdhui().getTime();
	return taches.liste
		.filter((t) => !estFaite(t))
		.filter((t) => {
			const c = ficheCatalogue(t.catalogue_id);
			if (!t.echeance || !(c?.recurrente || c?.special)) return true;
			const d = /** @type {Date} */ (date(t.echeance)).getTime();
			// Déclarations : visibles 15 jours avant l'échéance
			return d - (c.special ? 15 : c.anticipation_jours) * 86400_000 <= auj;
		})
		.sort((a, b) => Number(b.demande_client) - Number(a.demande_client) || (a.echeance ?? '9').localeCompare(b.echeance ?? '9'));
}

/** Tâches d'une entreprise @param {string} entrepriseId */
export const tachesDeLEntreprise = (entrepriseId) => taches.liste.filter((t) => t.entreprise_id === entrepriseId);
/** Assignations d'une entreprise @param {string} entrepriseId */
export const assignationsDe = (entrepriseId) => taches.assignations.filter((a) => a.entreprise_id === entrepriseId);
/** Justificatifs d'une tâche @param {string} tacheId */
export const fichiersDe = (tacheId) => taches.fichiers.filter((f) => f.tache_id === tacheId);

/** Rythme lisible d'une tâche du catalogue @param {any} c */
export function rythme(c) {
	if (!c?.recurrente) return 'à la demande';
	const un = { jour: 'tous les jours', semaine: 'toutes les semaines', mois: 'tous les mois', annee: 'tous les ans' };
	const plusieurs = { jour: 'jours', semaine: 'semaines', mois: 'mois', annee: 'ans' };
	const f = /** @type {'mois'} */ (c.frequence);
	const base = c.intervalle > 1 ? `tous les ${c.intervalle} ${plusieurs[f]}` : un[f];
	if (/** @type {string} */ (f) === 'annee' && c.mois_annee)
		return `${base}, le ${String(c.jour_mois ?? 1).padStart(2, '0')}/${String(c.mois_annee).padStart(2, '0')}`;
	return c.jour_mois && (f === 'mois' || /** @type {string} */ (f) === 'annee') ? `${base}, le ${c.jour_mois}` : base;
}

// ---------------------------------------------------------------- écriture

/** @param {string} table @param {Record<string, any>} valeurs */
async function inserer(table, valeurs) {
	const { data, error } = await supabase
		.from(table)
		.insert({ ...valeurs, espace_id: taches.espaceId })
		.select()
		.single();
	if (error) throw error;
	return data;
}

/** @param {'statuts_taches' | 'taches_catalogue' | 'taches' | 'choses_a_faire' | 'taches_assignees'} table @param {string} id @param {Record<string, any>} valeurs */
export async function modifierTache(table, id, valeurs) {
	const { error } = await supabase.from(table).update(valeurs).eq('id', id);
	if (error) throw error;
	const cle = { statuts_taches: 'statuts', taches_catalogue: 'catalogue', taches: 'liste', choses_a_faire: 'choses', taches_assignees: 'assignations' }[table];
	const x = /** @type {any[]} */ (taches[/** @type {'liste'} */ (cle)]).find((y) => y.id === id);
	if (x) Object.assign(x, valeurs);
	if (table === 'choses_a_faire' && x) suivreAgenda(x, valeurs);
}

/** @param {Record<string, any>} valeurs */
export async function creerCatalogue(valeurs) {
	const data = await inserer('taches_catalogue', valeurs);
	taches.catalogue = [...taches.catalogue, data].sort((a, b) => a.nom.localeCompare(b.nom));
	return data;
}

/** @param {string} nom */
export async function creerStatut(nom) {
	const data = await inserer('statuts_taches', { nom: nom.trim(), ordre: taches.statuts.length + 1 });
	taches.statuts = [...taches.statuts, data];
	return data;
}

/** @param {string} catalogueId @param {string} entrepriseId @param {string} premiere */
/** @param {string} catalogueId @param {string} entrepriseId @param {string} premiere @param {string | null} [fin] */
export async function assigner(catalogueId, entrepriseId, premiere, fin = null) {
	/** @type {Record<string, any>} */
	const args = { p_catalogue: catalogueId, p_entreprise: entrepriseId, p_premiere: premiere || null };
	if (fin) args.p_fin = fin; // migration 18
	const { error } = await supabase.rpc('assigner_tache', args);
	if (error) throw error;
	await chargerTaches(taches.espaceId);
}

/** @param {string} assignationId */
export async function desassigner(assignationId) {
	const { error } = await supabase.rpc('desassigner_tache', { p_assignation: assignationId });
	if (error) throw error;
	await chargerTaches(taches.espaceId);
}

/** Tâche ponctuelle hors assignation (ex. un DAE à la demande) @param {Record<string, any>} valeurs */
export async function creerTache(valeurs) {
	const data = await inserer('taches', { statut_id: statutCle('a_faire')?.id ?? null, ...valeurs });
	taches.liste = [...taches.liste, data];
	return data;
}

/**
 * Change le statut ; « Faite » crée le temps d'une tâche au forfait.
 * @param {any} t @param {string} statutId @returns {Promise<boolean>} provisoire ?
 */
export async function changerStatut(t, statutId) {
	const { data, error } = await supabase.rpc('changer_statut_tache', { p_tache: t.id, p_statut: statutId });
	if (error) throw error;
	const { data: maj, error: e2 } = await supabase.from('taches').select('*').eq('id', t.id).single();
	if (e2) throw e2;
	Object.assign(t, maj);
	return !!data;
}

/** Démarre le chrono sur une tâche au temps réel @param {any} t */
export async function chronoSurTache(t) {
	const clientId = t.client_id ?? ref.entreprises.find((e) => e.id === t.entreprise_id)?.client_id ?? null;
	await demarrer(taches.espaceId ?? '', { client_id: clientId, note: libelleTache(t), tache_id: t.id, entreprise_id: t.entreprise_id ?? null });
	const enCours = statutCle('en_cours');
	if (enCours && !estFaite(t) && t.statut_id !== enCours.id) await changerStatut(t, enCours.id);
}

/** Démarre le chrono sur une chose à faire liée à un client @param {any} c */
export async function chronoSurChose(c) {
	const clientId = c.client_id ?? ref.entreprises.find((e) => e.id === c.entreprise_id)?.client_id ?? null;
	await demarrer(taches.espaceId ?? '', { client_id: clientId, note: c.titre, chose_id: c.id, entreprise_id: c.entreprise_id ?? null });
	const enCours = statutCle('en_cours');
	if (enCours && !c.fait_le && c.statut_id !== enCours.id) await modifierTache('choses_a_faire', c.id, { statut_id: enCours.id }).catch(() => {});
	if (enCours && !c.fait_le) c.statut_id = enCours.id;
}

/** Statut affiché d'une chose à faire (sans statut : À faire) @param {any} c */
export function statutChose(c) {
	if (c.fait_le) return { libelle: statutCle('faite')?.nom ?? 'Faite', ton: 'faite' };
	const s = c.statut_id ? statut(c.statut_id) : statutCle('a_faire');
	const cle = s?.cle ?? 'a_faire';
	return { libelle: s?.nom ?? 'À faire', ton: cle };
}

/** Coche ou décoche une chose à faire @param {any} c @param {boolean} faite */
export async function marquerChose(c, faite) {
	await modifierTache('choses_a_faire', c.id, { fait_le: faite ? new Date().toISOString() : null });
	c.fait_le = faite ? new Date().toISOString() : null;
}

/** Dépose un justificatif sur une tâche @param {any} t @param {File} fichier */
export async function deposerJustificatif(t, fichier) {
	const id = crypto.randomUUID();
	const propre = fichier.name.replace(/[^\w.\-]+/g, '_');
	const chemin = `${taches.espaceId}/${id}/${propre}`;
	const { error } = await supabase.storage.from('fichiers').upload(chemin, fichier, { contentType: fichier.type || undefined });
	if (error) throw error;
	const data = await inserer('fichiers', { chemin, nom: fichier.name, taille: fichier.size, type: fichier.type || null, tache_id: t.id });
	taches.fichiers = [...taches.fichiers, data];
	t.provisoire = false;
}

/** Peut-on changer l'échéance ? Pas pour une occurrence d'une tâche récurrente (la règle la recalculerait). @param {any} t */
export function echeanceModifiable(t) {
	if (!t.assignation_id) return true;
	return !taches.catalogue.find((c) => c.id === t.catalogue_id)?.recurrente;
}

/** Change l'échéance d'une tâche ; pour une tâche ponctuelle assignée, l'assignation suit. @param {any} t @param {string} date AAAA-MM-JJ */
export async function changerEcheance(t, date) {
	if (!date || date === t.echeance) return;
	await modifierTache('taches', t.id, { echeance: date });
	if (t.assignation_id) {
		const { error } = await supabase.from('taches_assignees').update({ premiere_echeance: date }).eq('id', t.assignation_id);
		if (error) throw error;
		await chargerTaches(taches.espaceId);
	}
}

/** Met un justificatif à la corbeille @param {any} f */
export async function supprimerJustificatif(f) {
	const { error } = await supabase.from('fichiers').update({ deleted_at: new Date().toISOString() }).eq('id', f.id);
	if (error) throw error;
	taches.fichiers = taches.fichiers.filter((x) => x.id !== f.id);
}

/** Ouvre un fichier (lien temporaire) @param {any} f */
export async function ouvrirFichier(f) {
	const { data, error } = await supabase.storage.from('fichiers').createSignedUrl(f.chemin, 300);
	if (error) throw error;
	window.open(data.signedUrl, '_blank', 'noopener');
}

/** @param {Record<string, any>} valeurs */
export async function creerChose(valeurs) {
	const data = await inserer('choses_a_faire', valeurs);
	taches.choses = [...taches.choses, data];
	return data;
}

/** @param {string} clientId @param {string[]} garder */
export async function arreterPrestation(clientId, garder) {
	const { error } = await supabase.rpc('arreter_prestation', { p_client: clientId, p_garder: garder });
	if (error) throw error;
	await chargerTaches(taches.espaceId);
}

/**
 * Échéance proposée : la prochaine selon la règle de la tâche (jour du mois, JJ/MM),
 * sinon la plus proche à venir parmi les tâches déjà créées ; sinon rien, à saisir.
 * @param {string} catId
 */
export function prochaineEcheance(catId) {
	const c = ficheCatalogue(catId);
	if (!c) return '';
	const auj = new Date();
	auj.setHours(0, 0, 0, 0);
	const jour = Number(c.jour_mois) || (c.mois_annee ? 1 : 0);
	/** @param {number} a @param {number} m */
	const dateDe = (a, m) => new Date(a, m, Math.min(jour, new Date(a, m + 1, 0).getDate()));
	if (jour && c.mois_annee) {
		let d = dateDe(auj.getFullYear(), Number(c.mois_annee) - 1);
		if (d < auj) d = dateDe(auj.getFullYear() + 1, Number(c.mois_annee) - 1);
		return versChampJour(d);
	}
	if (jour && c.frequence === 'mois') {
		let d = dateDe(auj.getFullYear(), auj.getMonth());
		if (d < auj) d = dateDe(auj.getFullYear(), auj.getMonth() + 1);
		return versChampJour(d);
	}
	const aujTexte = versChampJour(auj);
	const avenir = taches.liste.filter((t) => t.catalogue_id === catId && t.echeance && t.echeance >= aujTexte).map((t) => t.echeance).sort();
	return avenir[0] ?? '';
}
