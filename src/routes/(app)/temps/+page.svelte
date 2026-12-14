<script>
	import { libelleStatut } from '#lib/statut.js';
	import { supabase } from '#lib/supabase.js';
	import { espaces } from '#lib/espace.svelte.js';
	import { ref, nomClient, nomProjet, nomAffiche } from '#lib/referentiel.svelte.js';
	import { chrono } from '#lib/chrono.svelte.js';
	import { secondes, minutesArrondies, hm, hms, hhmm, heure, jour, joursOuvres } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import ChronoBarre from '#lib/ChronoBarre.svelte';
	import TempsFormulaire from '#lib/TempsFormulaire.svelte';
	import LigneGlissable from '#lib/LigneGlissable.svelte';
	import { page } from '$app/state';
	import { goto } from '$app/navigation';

	/** @type {any[]} */
	let temps = $state([]);
	let erreur = $state('');
	/** @type {{ temps: any, etiquettes: string[] } | null} */
	let edition = $state(null);
	let ajout = $state(false);
	$effect(() => {
		if (page.url.searchParams.has('ajout')) ajout = true;
	});

	function debutDuMois() {
		const d = new Date();
		return new Date(d.getFullYear(), d.getMonth(), 1);
	}
	function debutPeriode() {
		// Le mois en cours, et au moins les 7 derniers jours pour le journal
		const septJours = new Date();
		septJours.setHours(0, 0, 0, 0);
		septJours.setDate(septJours.getDate() - 6);
		const m = debutDuMois();
		return m < septJours ? m : septJours;
	}

	async function charger() {
		if (!espaces.actifId) return;
		const { data, error } = await supabase
			.from('temps')
			.select('*, temps_etiquettes(etiquette_id)')
			.eq('espace_id', espaces.actifId)
			.is('deleted_at', null)
			.gte('debut', debutPeriode().toISOString())
			.order('debut', { ascending: false });
		if (error) erreur = messageErreur(error);
		else temps = data ?? [];
	}

	$effect(() => {
		espaces.actifId;
		chrono.version;
		charger();
	});

	let pas = $derived(ref.reglages.arrondi_minutes ?? 15);
	let objectif = $derived(ref.reglages.objectif_jour_minutes ?? 180);

	/** minutes facturables arrondies d'un temps (le chrono en cours compte jusqu'à maintenant) */
	function minutesFacturables(t) {
		if (!t.facturable) return 0;
		const fin = t.fin ?? new Date(chrono.maintenant);
		return minutesArrondies(secondes(t.debut, fin), pas);
	}

	let aujourdhui = $derived.by(() => {
		const d = new Date();
		d.setHours(0, 0, 0, 0);
		return temps.filter((t) => new Date(t.debut) >= d).reduce((s, t) => s + minutesFacturables(t), 0);
	});

	let mois = $derived.by(() => {
		const m = debutDuMois();
		const total = temps.filter((t) => new Date(t.debut) >= m).reduce((s, t) => s + minutesFacturables(t), 0);
		const jours = Math.max(1, joursOuvres(m, new Date()));
		return { total, jours, moyenne: total / jours };
	});

	/** Temps regroupés par jour pour le journal */
	let parJour = $derived.by(() => {
		const septJours = new Date();
		septJours.setHours(0, 0, 0, 0);
		septJours.setDate(septJours.getDate() - 6);
		/** @type {Map<string, any[]>} */
		const groupes = new Map();
		for (const t of temps) {
			if (!t.fin || new Date(t.debut) < septJours) continue;
			const cle = jour(t.debut);
			if (!groupes.has(cle)) groupes.set(cle, []);
			groupes.get(cle)?.push(t);
		}
		return [...groupes.entries()];
	});

	/** @param {any} t */
	function etiquettesDe(t) {
		return (t.temps_etiquettes ?? []).map((x) => x.etiquette_id);
	}
	/** @param {any} t */
	function nomsEtiquettes(t) {
		return etiquettesDe(t)
			.map((id) => ref.etiquettes.find((e) => e.id === id)?.nom)
			.filter(Boolean)
			.join(', ');
	}

	/** Dernier temps supprimé, pour pouvoir annuler @type {any} */
	let supprime = $state(null);
	/** @type {ReturnType<typeof setTimeout> | undefined} */
	let minuteurSupprime;

	/** Corbeille : on marque deleted_at, rien n'est effacé @param {any} t */
	async function supprimer(t) {
		erreur = '';
		const { error } = await supabase.from('temps').update({ deleted_at: new Date().toISOString() }).eq('id', t.id);
		if (error) {
			erreur = messageErreur(error);
			return;
		}
		temps = temps.filter((x) => x.id !== t.id);
		supprime = t;
		clearTimeout(minuteurSupprime);
		minuteurSupprime = setTimeout(() => (supprime = null), 6000);
	}

	async function annulerSuppression() {
		const t = supprime;
		supprime = null;
		const { error } = await supabase.from('temps').update({ deleted_at: null }).eq('id', t.id);
		if (error) erreur = messageErreur(error);
		charger();
	}

	/** @param {boolean} change */
	function fermer(change) {
		edition = null;
		ajout = false;
		if (page.url.search) goto('/temps', { replaceState: true });
		if (change) charger();
	}

	/** @param {number} valeur @param {number} cible */
	function pourcent(valeur, cible) {
		return cible ? Math.min(100, Math.round((valeur / cible) * 100)) : 0;
	}
</script>

<div class="haut" class:chrono-actif={!!chrono.enCours}>
<section class="objectifs" aria-label="Objectifs">
	<div class="objectif">
		<p class="titre">Aujourd'hui</p>
		<p class="valeur">{hm(aujourdhui)} <span>/ {hm(objectif)}</span></p>
		<div class="barre" role="progressbar" aria-valuenow={pourcent(aujourdhui, objectif)} aria-valuemin="0" aria-valuemax="100" aria-label="Objectif du jour">
			<span style:width="{pourcent(aujourdhui, objectif)}%"></span>
		</div>
	</div>
	<div class="objectif">
		<p class="titre">Moyenne du mois, pour {mois.jours} jour{mois.jours > 1 ? 's' : ''} ouvré{mois.jours > 1 ? 's' : ''}</p>
		<p class="valeur">{hm(mois.moyenne)} <span>/ {hm(objectif)}</span></p>
		<div class="barre" role="progressbar" aria-valuenow={pourcent(mois.moyenne, objectif)} aria-valuemin="0" aria-valuemax="100" aria-label="Moyenne du mois">
			<span style:width="{pourcent(mois.moyenne, objectif)}%"></span>
		</div>
	</div>
</section>

{#if espaces.actifId}
	<div class="place-chrono"><ChronoBarre espaceId={espaces.actifId} /></div>
{/if}
</div>


<div class="entete-journal">
	<h2>Les 7 derniers jours</h2>
	<button class="bouton secondaire" onclick={() => (ajout = true)}>+ Ajouter un temps</button>
</div>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if parJour.length === 0}
	<p class="vide">Aucun temps ces 7 derniers jours.</p>
{/if}

{#each parJour as [date, liste] (date)}
	<h3>{date} <span>{hhmm(liste.filter((t) => t.facturable).reduce((s, t) => s + secondes(t.debut, t.fin ?? new Date(chrono.maintenant)), 0))} facturables ({hhmm(liste.reduce((s, t) => s + secondes(t.debut, t.fin ?? new Date(chrono.maintenant)), 0))} réalisés)</span></h3>
	<ul class="journal">
		{#each liste as t (t.id)}
			<li>
				<LigneGlissable id={t.id} onouvrir={() => (edition = { temps: t, etiquettes: etiquettesDe(t) })} onsupprimer={() => supprimer(t)}>
					<span class="ligne">
					<span class="heures">{heure(t.debut)} à {heure(t.fin)}</span>
					<span class="quoi">
						<strong>{nomAffiche(t) || 'Sans client'}</strong>
						{#if nomProjet(t.projet_id)}<span class="projet">#{nomProjet(t.projet_id)}</span>{/if}
						{#if t.note}<span class="note">{t.note}</span>{/if}
						{#if nomsEtiquettes(t)}<span class="etiq">{nomsEtiquettes(t)}</span>{/if}
					</span>
					<span class="duree">
						{hms(secondes(t.debut, t.fin))}
						{#if libelleStatut(t) !== 'À facturer'}<small>{libelleStatut(t).toLowerCase()}</small>{/if}
					</span>
					</span>
				</LigneGlissable>
			</li>
		{/each}
	</ul>
{/each}

{#if supprime}
	<div class="annulation" role="status">
		Temps supprimé <button class="lien" onclick={annulerSuppression}>Annuler</button>
	</div>
{/if}

{#if (edition || ajout) && espaces.actifId}
	<TempsFormulaire espaceId={espaces.actifId} temps={edition?.temps} etiquettesDuTemps={edition?.etiquettes ?? []} {fermer} />
{/if}

<style>
	.haut {
		display: flex;
		flex-direction: column;
	}
	@media (max-width: 900px) {
		.haut.chrono-actif .place-chrono {
			order: -1;
			margin-bottom: 1rem;
		}
	}
	.objectifs {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
		gap: 1rem;
		margin-bottom: 1rem;
	}
	.objectif {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem;
	}
	.titre {
		margin: 0;
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.valeur {
		margin: 0.2rem 0 0.5rem;
		font-family: var(--police-titre);
		font-size: 1.7rem;
		font-weight: 600;
		color: var(--encre);
		font-variant-numeric: tabular-nums;
	}
	.valeur span {
		font-size: 1rem;
		font-weight: 400;
		color: var(--texte-doux);
	}
	.barre {
		height: 8px;
		background: var(--accent-clair);
		border-radius: 999px;
		overflow: hidden;
	}
	.barre span {
		display: block;
		height: 100%;
		background: var(--accent);
	}
	.detail {
		margin: 0.5rem 0 0;
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	.entete-journal {
		display: flex;
		justify-content: space-between;
		align-items: center;
		margin-top: 1.5rem;
		gap: 1rem;
		flex-wrap: wrap;
	}
	h2 {
		margin: 0;
		font-size: 1.2rem;
	}
	h3 {
		font-size: 1rem;
		margin: 1.25rem 0 0.4rem;
		display: flex;
		justify-content: space-between;
	}
	h3 span {
		font-weight: 400;
		color: var(--texte-doux);
		font-variant-numeric: tabular-nums;
	}
	.journal {
		list-style: none;
		margin: 0;
		padding: 0;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
	}
	.journal li + li {
		border-top: 1px solid var(--bord);
	}
	.ligne {
		display: grid;
		grid-template-columns: 7.5rem 1fr auto;
		gap: 0.75rem;
		width: 100%;
		text-align: left;
		font: inherit;
		background: none;
		border: 0;
		padding: 0.7rem 0.9rem;
	}
	.journal :global(.contenu:hover) {
		background: var(--fond);
	}
	.journal li {
		overflow: hidden;
	}
	.journal li:first-child {
		border-radius: var(--rayon) var(--rayon) 0 0;
	}
	.journal li:last-child {
		border-radius: 0 0 var(--rayon) var(--rayon);
	}
	.journal li:only-child {
		border-radius: var(--rayon);
	}
	.annulation {
		position: fixed;
		left: 50%;
		bottom: 1.5rem;
		transform: translateX(-50%);
		background: var(--encre);
		color: #fff;
		padding: 0.55rem 1.1rem;
		display: flex;
		gap: 1rem;
		align-items: center;
		white-space: nowrap;
		border-radius: 999px;
		z-index: 30;
	}
	.annulation .lien {
		color: #fff;
		font-weight: 600;
	}
	.heures,
	.duree {
		font-variant-numeric: tabular-nums;
	}
	.quoi {
		display: flex;
		flex-wrap: wrap;
		gap: 0.2rem 0.6rem;
	}
	.projet,
	.note,
	.etiq,
	small {
		color: var(--texte-doux);
	}
	.etiq {
		font-style: italic;
	}
	.duree {
		text-align: right;
		display: flex;
		flex-direction: column;
	}
	.vide {
		color: var(--texte-doux);
	}
	@media (max-width: 560px) {
		.ligne {
			grid-template-columns: 1fr auto;
		}
		.heures {
			grid-column: 1 / -1;
			font-size: 0.85rem;
			color: var(--texte-doux);
		}
	}
</style>
