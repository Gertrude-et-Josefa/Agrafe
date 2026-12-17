<script>
	import { page } from '$app/state';
	import PanneauTache from '#lib/PanneauTache.svelte';
	import PanneauChose from '#lib/PanneauChose.svelte';
	import Catalogue from './Catalogue.svelte';
	import Statistiques from './Statistiques.svelte';
	import AgendaSemaine from './AgendaSemaine.svelte';
	import Historique from './Historique.svelte';
	import { taches } from '#lib/taches.svelte.js';

	/** @type {'agenda' | 'historique' | 'catalogue' | 'statistiques'} */
	let onglet = $state(/** @type {any} */ (page.url.searchParams.get('onglet')) ?? 'agenda');
	/** @type {string | null} */
	let ouverte = $state(null);
	// Ouverture demandée ailleurs (fin de chrono, « est faite ? » : oui)
	$effect(() => {
		const o = taches.aOuvrir;
		if (!o?.tache) return;
		taches.aOuvrir = null;
		onglet = 'agenda';
		ouverte = o.tache;
	});
	let nouvelleTache = $state(0);

	const tache = $derived(taches.liste.find((t) => t.id === ouverte) ?? null);
	const chose = $derived(tache ? null : ((taches.choses ?? []).find((c) => c.id === ouverte) ?? null));
</script>

<div class="haut">
	<h1>Tâches</h1>
	{#if onglet === 'catalogue'}<button class="bouton" onclick={() => nouvelleTache++}>+ Nouvelle tâche</button>{/if}
</div>

<div class="onglets" role="tablist" aria-label="Tâches">
	<button role="tab" aria-selected={onglet === 'agenda'} onclick={() => (onglet = 'agenda')}>Agenda</button>
	<button role="tab" aria-selected={onglet === 'historique'} onclick={() => ((onglet = 'historique'), (ouverte = null))}>Historique</button>
	<button role="tab" aria-selected={onglet === 'catalogue'} onclick={() => (onglet = 'catalogue')}>Catalogue</button>
	<button role="tab" aria-selected={onglet === 'statistiques'} onclick={() => (onglet = 'statistiques')}>Statistiques</button>
</div>

{#if !taches.pret}
	<p class="doux">Chargement…</p>
{:else if !taches.disponible}
	<p class="message erreur">Tâches : la base n'est pas encore à jour (migration 11 à passer dans Supabase).</p>
{:else}
	{#if onglet === 'catalogue'}
		<Catalogue nouveau={nouvelleTache} />
	{:else if onglet === 'statistiques'}
		<Statistiques />
	{:else}
		<div class="disposition">
			<div class="colonne">
				{#if onglet === 'agenda'}
					<AgendaSemaine {ouverte} onouvrir={(t) => (ouverte = ouverte === t.id ? null : t.id)} onouvrirChose={(c) => (ouverte = ouverte === c.id ? null : c.id)} />
				{:else}
					<Historique {ouverte} onouvrir={(t) => (ouverte = ouverte === t.id ? null : t.id)} />
				{/if}
			</div>
			{#if tache}
				<div class="cote"><PanneauTache t={tache} onfermer={() => (ouverte = null)} /></div>
			{:else if chose}
				<div class="cote"><PanneauChose c={chose} onfermer={() => (ouverte = null)} /></div>
			{/if}
		</div>
	{/if}
{/if}

<style>
	h1 {
		margin: 0;
	}
	.haut {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.75rem;
	}
	.onglets {
		display: flex;
		gap: 0.1rem;
		margin: 1rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.onglets button {
		font: inherit;
		background: none;
		border: 0;
		border-bottom: 3px solid transparent;
		margin-bottom: -1px;
		padding: 0.6rem 0.9rem;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.onglets button[aria-selected='true'] {
		color: var(--encre);
		font-weight: 600;
		border-bottom-color: var(--citron);
	}
	.disposition {
		display: flex;
		flex-wrap: wrap;
		gap: 1rem;
		align-items: flex-start;
	}
	.colonne {
		flex: 999 1 560px;
		min-width: 0;
		display: flex;
		flex-direction: column;
		gap: 1rem;
	}
	/* Le panneau s'ouvre par-dessus, l'agenda garde toute sa largeur */
	.cote {
		position: fixed;
		top: 1rem;
		right: 1rem;
		max-height: calc(100vh - 2rem);
		z-index: 40;
		width: min(440px, calc(100vw - 2rem));
		overflow-y: auto;
		border-radius: var(--rayon);
		box-shadow: 0 16px 40px rgb(3 45 50 / 0.22);
	}
	.doux {
		color: var(--texte-doux);
	}
	@media (max-width: 800px) {
		.cote {
			position: static;
			width: auto;
			overflow: visible;
			box-shadow: none;
			order: -1;
		}
	}
</style>
