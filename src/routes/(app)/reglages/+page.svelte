<script>
	import { auth, deconnexion } from '#lib/session.svelte.js';
	import { espaceActif } from '#lib/espace.svelte.js';
	import { VERSION } from '#lib/version.js';

	let actif = $derived(espaceActif());
	let verification = $state('');

	async function verifierMiseAJour() {
		verification = 'Vérification…';
		try {
			const r = await fetch('/', { cache: 'no-store' });
			const html = await r.text();
			const courant = [...document.scripts].map((s) => s.src).find((s) => s.includes('/_app/'));
			const nom = courant ? courant.split('/').pop() : null;
			if (nom && !html.includes(nom)) {
				verification = 'Une nouvelle version est disponible, rechargement…';
				setTimeout(() => location.reload(), 800);
			} else {
				verification = 'Vous avez la dernière version.';
			}
		} catch {
			verification = 'Impossible de vérifier pour le moment.';
		}
	}
</script>

<h1>Réglages</h1>

<section class="carte">
	<h2>Mon compte</h2>
	<p>{auth.session?.user?.user_metadata?.nom ?? ''}<br /><span class="doux">{auth.session?.user?.email}</span></p>
	<button class="bouton secondaire" onclick={deconnexion}>Se déconnecter</button>
</section>

<section class="carte">
	<h2>Espace</h2>
	<p>{actif?.nom}<br /><span class="doux">{actif?.type === 'prestataire' ? 'Espace prestataire' : 'Espace entreprise'}</span></p>
	<p class="doux">Les réglages propres aux temps (arrondi, objectif, étiquettes) sont dans Gestion des temps, puis Réglages des temps.</p>
</section>

<section class="carte">
	<h2>Application</h2>
	<p>Agrafe, version {VERSION}</p>
	<button class="bouton secondaire" onclick={verifierMiseAJour}>Vérifier les mises à jour</button>
	{#if verification}<p class="doux" role="status">{verification}</p>{/if}
</section>

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		margin-bottom: 1rem;
	}
	h2 {
		margin-top: 0;
	}
	.doux {
		color: var(--texte-doux);
	}
</style>
