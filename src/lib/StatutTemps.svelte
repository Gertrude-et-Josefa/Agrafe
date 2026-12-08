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
	{#if onchange}
		<button
			type="button"
			class="interrupteur"
			role="switch"
			aria-checked={t.facturable}
			onclick={() => onchange(t.facturable ? { facturable: false, facture: false, paye: false } : { facturable: true })}
		>
			<span class="glissiere"><span class="rond"></span></span>
			<span class="principal">{t.facturable ? 'Facturable' : 'Non facturable'}</span>
		</button>
	{:else}
		<span class="principal">{t.facturable ? 'Facturable' : 'Non facturable'}</span>
	{/if}
	{#if t.facturable}
		<span class="sous" class:decale={!!onchange}>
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
	.interrupteur {
		display: inline-flex;
		align-items: center;
		gap: 0.45rem;
		font: inherit;
		background: none;
		border: 0;
		padding: 0;
		cursor: pointer;
		color: var(--texte);
	}
	.glissiere {
		position: relative;
		flex: none;
		width: 2.1rem;
		height: 1.2rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		border: 1px solid var(--bord);
		transition: background 0.15s ease;
	}
	.rond {
		position: absolute;
		top: 2px;
		left: 2px;
		width: calc(1.2rem - 6px);
		height: calc(1.2rem - 6px);
		border-radius: 50%;
		background: #fff;
		box-shadow: 0 1px 2px rgb(0 0 0 / 0.25);
		transition: transform 0.15s ease;
	}
	.interrupteur[aria-checked='true'] .glissiere {
		background: var(--citron);
		border-color: var(--petrole);
	}
	.interrupteur[aria-checked='true'] .rond {
		transform: translateX(0.9rem);
	}
	.interrupteur[aria-checked='false'] .principal {
		color: var(--texte-doux);
	}
	.sous {
		display: flex;
		flex-wrap: wrap;
		gap: 0.25rem;
	}
	.sous.decale {
		padding-left: 2.55rem;
	}
	.pastille {
		-webkit-print-color-adjust: exact;
		print-color-adjust: exact;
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
