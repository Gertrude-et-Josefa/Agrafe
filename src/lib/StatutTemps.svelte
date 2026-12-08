<script>
	/**
	 * Statut d'un temps : Facturable ou Non facturable, et dessous les sous-statuts.
	 * Avec onchange, un clic sur un sous-statut le bascule (oui en vert, non en corail).
	 * @type {{
	 *   t: { facturable: boolean, facture: boolean, paye: boolean },
	 *   onchange?: (champs: Record<string, boolean>) => void
	 * }}
	 */
	let { t, onchange = undefined } = $props();
</script>

<span class="statut">
	<span class="principal">{t.facturable ? 'Facturable' : 'Non facturable'}</span>
	{#if t.facturable}
		<span class="sous">
			{#if onchange}
				<button type="button" class="pastille" class:oui={t.facture} aria-pressed={t.facture} onclick={() => onchange({ facture: !t.facture })}>
					{t.facture ? 'Facturé' : 'Non facturé'}
				</button>
				<button type="button" class="pastille" class:oui={t.paye} aria-pressed={t.paye} onclick={() => onchange({ paye: !t.paye })}>
					{t.paye ? 'Payé' : 'Non payé'}
				</button>
			{:else}
				<span class="pastille" class:oui={t.facture}>{t.facture ? 'Facturé' : 'Non facturé'}</span>
				<span class="pastille" class:oui={t.paye}>{t.paye ? 'Payé' : 'Non payé'}</span>
			{/if}
		</span>
	{/if}
</span>

<style>
	.statut {
		display: inline-flex;
		flex-direction: column;
		gap: 0.2rem;
	}
	.principal {
		font-weight: 500;
	}
	.sous {
		display: flex;
		flex-wrap: wrap;
		gap: 0.25rem;
	}
	.pastille {
		font: inherit;
		font-size: 0.75rem;
		padding: 0.05rem 0.5rem;
		border-radius: 999px;
		white-space: nowrap;
		border: 1px solid var(--corail);
		background: color-mix(in srgb, var(--corail) 14%, white);
		color: var(--petrole);
	}
	.pastille.oui {
		border-color: var(--citron);
		background: var(--citron);
		font-weight: 600;
	}
	button.pastille {
		cursor: pointer;
	}
	button.pastille:hover {
		filter: brightness(0.95);
	}
</style>
