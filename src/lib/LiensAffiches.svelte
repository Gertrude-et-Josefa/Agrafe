<script>
	/** @type {{ liste: any[], onretirer?: (l: any) => void }} */
	let { liste, onretirer = undefined } = $props();
</script>

{#each liste as l (l.id ?? l.url)}
	<span class="lien-joint">
		<a href={l.url} target="_blank" rel="noopener noreferrer" title={l.url}>
			{#if l.dossier}
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M3 7h6l2 2h10v10H3z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" /></svg>
			{:else}
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M10 14a4 4 0 0 0 6 0l3-3a4 4 0 0 0-6-6l-1 1M14 10a4 4 0 0 0-6 0l-3 3a4 4 0 0 0 6 6l1-1" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" /></svg>
			{/if}
			<span>{l.nom}</span>
		</a>
		{#if onretirer}
			<button type="button" aria-label="Retirer le lien {l.nom}" onclick={() => onretirer(l)}>×</button>
		{/if}
	</span>
{/each}

<style>
	.lien-joint {
		display: inline-flex;
		align-items: center;
		max-width: 100%;
		margin: 0.25rem 0.4rem 0 0;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		font-size: 0.85rem;
	}
	a {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		min-width: 0;
		padding: 0.35rem 0.7rem;
		color: var(--petrole);
		text-decoration: none;
	}
	a span {
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	button {
		border: 0;
		background: transparent;
		color: var(--texte-doux);
		font-size: 1.05rem;
		padding: 0 0.5rem 0 0;
		cursor: pointer;
	}
</style>
