<script>
	import { page } from '$app/state';
	import { goto } from '$app/navigation';
	import BaseReferentiel from './BaseReferentiel.svelte';
	import EspacesPacks from './EspacesPacks.svelte';

	const onglet = $derived(page.url.searchParams.get('onglet') === 'packs' ? 'packs' : 'base');
	/** @param {string} o */
	const choisir = (o) => goto(`/administration?onglet=${o}`, { replaceState: true });
</script>

<h1>Base de données et pack</h1>

<div class="onglets" role="tablist" aria-label="Administration">
	<button role="tab" aria-selected={onglet === 'base'} onclick={() => choisir('base')}>Base de données</button>
	<button role="tab" aria-selected={onglet === 'packs'} onclick={() => choisir('packs')}>Packs</button>
</div>

{#if onglet === 'packs'}
	<EspacesPacks />
{:else}
	<BaseReferentiel />
{/if}

<style>
	h1 {
		margin: 0 0 1rem;
	}
	.onglets {
		display: flex;
		flex-wrap: wrap;
		gap: 0.25rem;
		border-bottom: 1px solid var(--bord);
		margin-bottom: 1.25rem;
	}
	.onglets button {
		font: inherit;
		padding: 0.55rem 0.9rem;
		border: none;
		border-bottom: 3px solid transparent;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.onglets button[aria-selected='true'] {
		color: var(--petrole);
		border-bottom-color: var(--citron);
		font-weight: 600;
	}
</style>
