<script>
	import { miseAJour, installerMiseAJour } from '#lib/miseajour.svelte.js';
</script>

<div class="fond" role="presentation">
	<div class="fenetre" role="alertdialog" aria-modal="true" aria-labelledby="titre-maj">
		<img src="/marque/symbole.png" alt="" class="symbole" />
		<h2 id="titre-maj">Agrafe vient d'être mise à jour</h2>
		<p>Version {miseAJour.disponible}. Tes données sont gardées.</p>
		<button class="bouton large" disabled={miseAJour.enCours} onclick={installerMiseAJour}>
			{miseAJour.enCours ? 'Mise à jour…' : 'Obtenir la nouvelle version'}
		</button>
		<button class="lien plus-tard" onclick={() => (miseAJour.reportee = true)}>Plus tard</button>
	</div>
</div>

<style>
	.fond {
		position: fixed;
		inset: 0;
		z-index: 50;
		display: grid;
		place-items: center;
		padding: 1rem;
		background: rgb(3 45 50 / 0.45);
	}
	.fenetre {
		width: 100%;
		max-width: 380px;
		padding: 1.75rem 1.5rem 1.25rem;
		border-radius: var(--rayon);
		background: var(--carte);
		text-align: center;
	}
	.symbole {
		width: 64px;
		height: 64px;
	}
	h2 {
		margin: 0.75rem 0 0.4rem;
	}
	p {
		margin: 0 0 1.25rem;
		color: var(--texte-doux);
	}
	.large {
		width: 100%;
	}
	.plus-tard {
		margin-top: 0.9rem;
		font-size: 0.9rem;
		color: var(--texte-doux);
		text-decoration: none;
	}
</style>
