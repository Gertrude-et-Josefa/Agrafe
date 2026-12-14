<script>
	import { arret, repondreArret } from '#lib/arret.svelte.js';
	import { ref, nomEntreprise } from '#lib/referentiel.svelte.js';
	import { couleurClient, initiales, illustrationClient } from '#lib/couleurs.js';
	import { messageErreur } from '#lib/erreurs.js';

	/** « Terminée ? » à l'arrêt du chrono : oui coche, non laisse en cours, annuler laisse tourner. */
	let erreur = $state('');
	/** @param {'oui' | 'non' | 'annuler'} r */
	async function repondre(r) {
		erreur = '';
		try {
			await repondreArret(r);
		} catch (e) {
			erreur = messageErreur(e);
		}
	}
	const q = $derived(arret.question);
</script>

<svelte:window onkeydown={(e) => q && e.key === 'Escape' && repondre('annuler')} />

{#if erreur}<p class="message erreur flottant" role="alert">{erreur}</p>{/if}

{#if q}
	<div class="voile" role="presentation" onclick={(e) => e.target === e.currentTarget && repondre('annuler')}>
		<div class="question" role="alertdialog" aria-modal="true" aria-labelledby="question-titre">
			{#if q.entreprise}
				{@const e = ref.entreprises.find((x) => x.id === q.entreprise)}
				{#if illustrationClient(e?.client_id)}
					<img class="question-rond" src={illustrationClient(e?.client_id)} alt="" />
				{:else}
					<span class="question-rond" style:background={couleurClient(e?.client_id)} aria-hidden="true">{initiales(nomEntreprise(q.entreprise))}</span>
				{/if}
			{:else}
				<span class="question-rond" aria-hidden="true">✓</span>
			{/if}
			<h2 id="question-titre">« {q.libelle} » est terminée ?</h2>
			{#if q.entreprise}<p class="question-ent">{nomEntreprise(q.entreprise)}</p>{/if}
			<div class="question-boutons">
				<!-- svelte-ignore a11y_autofocus -->
				<button type="button" class="bouton" autofocus onclick={() => repondre('oui')}>Oui</button>
				<button type="button" class="bouton secondaire" onclick={() => repondre('non')}>Non</button>
			</div>
			<button type="button" class="lien question-annuler" onclick={() => repondre('annuler')}>Annuler</button>
		</div>
	</div>
{/if}

<style>
	.flottant {
		position: fixed;
		left: 50%;
		bottom: 1rem;
		transform: translateX(-50%);
		z-index: 101;
	}
	.voile {
		position: fixed;
		inset: 0;
		z-index: 100;
		display: grid;
		place-items: center;
		padding: 1rem;
		background: rgb(3 45 50 / 0.45);
		backdrop-filter: blur(3px);
		animation: voile-arrivee 0.2s ease-out;
	}
	.question {
		width: min(100%, 380px);
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: 0.5rem;
		padding: 1.75rem 1.5rem 1.25rem;
		background: var(--carte);
		border-radius: calc(var(--rayon) * 1.5);
		box-shadow: 0 24px 48px rgb(3 45 50 / 0.25);
		text-align: center;
		animation: question-arrivee 0.3s cubic-bezier(0.34, 1.4, 0.64, 1);
	}
	img.question-rond {
		object-fit: cover;
	}
	.question-rond {
		width: 64px;
		height: 64px;
		margin-bottom: 0.4rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		background: var(--citron);
		color: var(--client-texte);
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.35rem;
		box-shadow: 0 0 0 6px var(--accent-clair);
	}
	.question h2 {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.2rem;
		line-height: 1.3;
		color: var(--petrole);
		overflow-wrap: anywhere;
	}
	.question-ent {
		margin: 0;
		color: var(--texte-doux);
		font-size: 0.92rem;
	}
	.question-boutons {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 0.6rem;
		width: 100%;
		margin-top: 0.9rem;
	}
	.question-boutons .bouton {
		width: 100%;
		justify-content: center;
	}
	.question-annuler {
		margin-top: 0.4rem;
		color: var(--texte-doux);
	}
	@keyframes voile-arrivee {
		from {
			opacity: 0;
		}
	}
	@keyframes question-arrivee {
		from {
			opacity: 0;
			transform: translateY(12px) scale(0.96);
		}
	}
	@media (prefers-reduced-motion: reduce) {
		.voile,
		.question {
			animation: none;
		}
	}
</style>
