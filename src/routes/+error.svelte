<script>
	import { page } from '$app/state';
</script>

<main class="erreur-page">
	<img src="/marque/symbole.png" alt="" width="56" height="56" />
	<h1>Oups, un souci d'affichage</h1>
	<p>{page.status === 404 ? 'Cette page n’existe pas.' : 'Recharge la page pour continuer.'}</p>
	<button class="bouton" onclick={() => location.reload()}>Recharger</button>
	<a class="lien" href="/temps">Retour au chrono</a>
</main>

<style>
	.erreur-page {
		min-height: 80vh;
		display: grid;
		place-content: center;
		justify-items: center;
		gap: 0.75rem;
		text-align: center;
		padding: 1rem;
	}
	h1 {
		margin: 0.5rem 0 0;
	}
	p {
		margin: 0;
		color: var(--texte-doux);
	}
</style>
