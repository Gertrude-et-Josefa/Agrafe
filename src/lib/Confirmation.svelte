<script>
	import { confirmation } from '#lib/confirmation.svelte.js';

	// La question est en deux temps : « Supprimer « X » ? » puis la précision éventuelle
	const parties = $derived.by(() => {
		const m = confirmation.ouverte?.message ?? '';
		const i = m.indexOf('?');
		return i > 0 && i < m.length - 1 ? [m.slice(0, i + 1), m.slice(i + 1).trim()] : [m, ''];
	});
</script>

<svelte:window onkeydown={(e) => confirmation.ouverte && e.key === 'Escape' && confirmation.ouverte.repondre(false)} />

{#if confirmation.ouverte}
	{@const o = confirmation.ouverte}
	<div class="voile" role="presentation" onclick={(e) => e.target === e.currentTarget && o.repondre(false)}>
		<div class="boite" role="alertdialog" aria-modal="true" aria-labelledby="confirmation-titre">
			<span class="pictogramme" class:danger={o.danger} aria-hidden="true">
				{#if o.danger}
					<svg viewBox="0 0 24 24" width="26" height="26"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12M10 11v5M14 11v5" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
				{:else}
					<svg viewBox="0 0 24 24" width="26" height="26"><path d="M12 8v5M12 16.5v.5M12 3l9.5 17h-19z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
				{/if}
			</span>
			<h2 id="confirmation-titre">{parties[0]}</h2>
			{#if parties[1]}<p>{parties[1]}</p>{/if}
			<div class="boutons">
				<button type="button" class="bouton secondaire" onclick={() => o.repondre(false)}>Annuler</button>
				<!-- svelte-ignore a11y_autofocus -->
				<button type="button" class="bouton" class:rouge={o.danger} autofocus onclick={() => o.repondre(true)}>{o.bouton}</button>
			</div>
		</div>
	</div>
{/if}

<style>
	.voile {
		position: fixed;
		inset: 0;
		z-index: 120;
		display: grid;
		place-items: center;
		padding: 1rem;
		background: rgb(3 45 50 / 0.45);
		backdrop-filter: blur(3px);
		animation: apparition 0.18s ease-out;
	}
	.boite {
		width: min(100%, 400px);
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: 0.5rem;
		padding: 1.6rem 1.5rem 1.25rem;
		background: var(--carte);
		border-radius: calc(var(--rayon) * 1.5);
		box-shadow: 0 24px 48px rgb(3 45 50 / 0.25);
		text-align: center;
		animation: arrivee 0.25s cubic-bezier(0.34, 1.4, 0.64, 1);
	}
	.pictogramme {
		width: 56px;
		height: 56px;
		margin-bottom: 0.3rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.pictogramme.danger {
		background: color-mix(in srgb, var(--corail) 22%, transparent);
		color: var(--corail);
	}
	h2 {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.1rem;
		line-height: 1.35;
		color: var(--petrole);
		overflow-wrap: anywhere;
	}
	p {
		margin: 0;
		color: var(--texte-doux);
		font-size: 0.92rem;
	}
	.boutons {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 0.6rem;
		width: 100%;
		margin-top: 0.9rem;
	}
	.boutons .bouton {
		width: 100%;
		justify-content: center;
	}
	.bouton.rouge {
		background: var(--corail);
		border-color: var(--corail);
		color: var(--petrole);
	}
	@keyframes apparition {
		from {
			opacity: 0;
		}
	}
	@keyframes arrivee {
		from {
			opacity: 0;
			transform: translateY(10px) scale(0.96);
		}
	}
	@media (prefers-reduced-motion: reduce) {
		.voile,
		.boite {
			animation: none;
		}
	}
</style>
