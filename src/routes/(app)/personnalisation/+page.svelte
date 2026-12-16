<script>
	import EditeurFiche from './EditeurFiche.svelte';
	import { fiches } from '#lib/fiches.svelte.js';
	import StatutsTaches from '#lib/StatutsTaches.svelte';
	import { taches } from '#lib/taches.svelte.js';
	import { page } from '$app/state';
	import Sites from '../documents/Sites.svelte';

	/** @type {'client' | 'entreprise' | 'statuts' | 'sites'} */
	let section = $state(page.url.searchParams.get('section') === 'sites' ? 'sites' : 'entreprise');
</script>

<h1>Personnalisation</h1>

<div class="mise-en-page">
	<nav aria-label="Personnalisation">
		<span class="groupe">Fiches</span>
		<button aria-current={section === 'client' ? 'page' : undefined} onclick={() => (section = 'client')}>Fiche client</button>
		<button aria-current={section === 'entreprise' ? 'page' : undefined} onclick={() => (section = 'entreprise')}>Fiches entreprise</button>
		<span class="groupe">Tâches</span>
		<button aria-current={section === 'statuts' ? 'page' : undefined} onclick={() => (section = 'statuts')}>Statuts</button>
		<span class="groupe">Accès</span>
		<button aria-current={section === 'sites' ? 'page' : undefined} onclick={() => (section = 'sites')}>Sites</button>
	</nav>

	<div class="contenu">
		{#if section === 'sites'}
			<Sites />
		{:else if section === 'statuts'}
			{#if taches.pret && taches.disponible}<StatutsTaches />{:else}<p class="doux">Chargement…</p>{/if}
		{:else if !fiches.pret}
			<p class="doux">Chargement…</p>
		{:else if !fiches.disponible}
			<p class="message erreur">Fiches : la base n'est pas encore à jour (migration 10 à passer dans Supabase).</p>
		{:else}
			{#key section}
				<EditeurFiche cible={section} />
			{/key}
		{/if}
	</div>
</div>

<style>
	h1 {
		margin: 0 0 1rem;
	}
	.mise-en-page {
		display: flex;
		flex-wrap: wrap;
		gap: 1.5rem;
		align-items: flex-start;
	}
	nav {
		flex: 1 1 200px;
		max-width: 240px;
		display: flex;
		flex-direction: column;
		gap: 0.25rem;
	}
	.groupe {
		font-size: 0.75rem;
		font-weight: 600;
		color: var(--texte-doux);
		text-transform: uppercase;
		letter-spacing: 0.04em;
		margin: 0.75rem 0 0.15rem;
	}
	nav button,
	nav a {
		font: inherit;
		text-align: left;
		padding: 0.55rem 0.75rem;
		border: 1px solid transparent;
		border-radius: var(--rayon-champ);
		background: none;
		color: var(--petrole);
		text-decoration: none;
		cursor: pointer;
	}
	nav [aria-current='page'] {
		background: var(--carte);
		border-color: var(--citron);
		font-weight: 600;
	}
	.contenu {
		flex: 999 1 520px;
		min-width: 0;
	}
	.doux {
		color: var(--texte-doux);
	}
	@media (max-width: 700px) {
		nav {
			max-width: none;
			flex-direction: row;
			flex-wrap: wrap;
		}
		.groupe {
			display: none;
		}
	}
</style>
