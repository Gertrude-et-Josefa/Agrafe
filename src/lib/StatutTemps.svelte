<script>
	/**
	 * Statut d'un temps : Facturable ou Non facturable, et dessous les sous-statuts.
	 * @type {{ t: { facturable: boolean, facture: boolean, paye: boolean } }}
	 */
	let { t } = $props();
</script>

<span class="statut">
	<span class="principal">{t.facturable ? 'Facturable' : 'Non facturable'}</span>
	{#if t.facturable}
		<span class="sous">
			<span class="pastille" class:oui={t.facture}>{t.facture ? 'Facturé' : 'Non facturé'}</span>
			<span class="pastille" class:oui={t.paye}>{t.paye ? 'Payé' : 'Non payé'}</span>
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
		font-size: 0.75rem;
		padding: 0.05rem 0.45rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		color: var(--texte-doux);
		white-space: nowrap;
	}
	.pastille.oui {
		background: var(--accent-clair);
		border-color: var(--petrole);
		color: var(--petrole);
		font-weight: 600;
	}
</style>
