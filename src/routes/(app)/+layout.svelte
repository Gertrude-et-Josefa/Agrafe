<script>
	import { page } from '$app/state';
	import { auth, deconnexion } from '#lib/session.svelte.js';
	import { espaces, espaceActif, chargerEspaces, choisirEspace } from '#lib/espace.svelte.js';
	import { chargerReferentiel } from '#lib/referentiel.svelte.js';
	import { chrono, chargerChrono } from '#lib/chrono.svelte.js';
	import { secondes, hms } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import CreationEspace from '#lib/CreationEspace.svelte';

	/** @type {{children: import('svelte').Snippet}} */
	let { children } = $props();

	let erreur = $state('');
	let pret = $state(false);
	let actif = $derived(espaceActif());

	const MENU = [
		{ href: '/temps', libelle: 'Gestion des temps' },
		{ href: '/clients', libelle: 'Clients' },
		{ href: '/reglages', libelle: 'Réglages' }
	];

	async function initialiser() {
		try {
			await chargerEspaces();
			pret = true;
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	// Données de l'espace actif (rechargées si on change d'espace)
	$effect(() => {
		const id = espaces.actifId;
		if (!id) return;
		Promise.all([chargerReferentiel(id), chargerChrono(id)]).catch((e) => (erreur = messageErreur(e)));
	});

	// Au retour sur l'onglet, on relit le chrono (il a pu être arrêté ailleurs)
	function auRetour() {
		if (document.visibilityState === 'visible' && espaces.actifId) chargerChrono(espaces.actifId).catch(() => {});
	}

	if (auth.session) initialiser();
</script>

<svelte:document onvisibilitychange={auRetour} />

{#if erreur}
	<p class="message erreur centre" role="alert">{erreur}</p>
{:else if !pret}
	<p class="doux centre">Chargement…</p>
{:else if !actif}
	<CreationEspace premier={true} />
{:else}
	<header>
		<a href="/temps" class="marque">Agrafe</a>
		{#if espaces.liste.length > 1}
			<select aria-label="Espace" value={espaces.actifId} onchange={(e) => choisirEspace(e.currentTarget.value)}>
				{#each espaces.liste as esp (esp.id)}<option value={esp.id}>{esp.nom}</option>{/each}
			</select>
		{:else}
			<span class="espace-nom">{actif.nom}</span>
		{/if}
		{#if chrono.enCours && page.url.pathname !== '/temps'}
			<a href="/temps" class="chrono-mini" aria-label="Chrono en cours, revenir au chrono">● {hms(secondes(chrono.enCours.debut, new Date(chrono.maintenant)))}</a>
		{/if}
		<button class="lien" onclick={deconnexion}>Se déconnecter</button>
	</header>

	<nav aria-label="Menu principal">
		{#each MENU as m (m.href)}
			<a href={m.href} aria-current={page.url.pathname === m.href || page.url.pathname.startsWith(m.href + '/') ? 'page' : undefined}>{m.libelle}</a>
		{/each}
	</nav>

	<main>
		{@render children()}
	</main>
{/if}

<style>
	header {
		display: flex;
		align-items: center;
		gap: 1rem;
		padding: 0.6rem 1.25rem;
		background: var(--encre);
		color: #fff;
		flex-wrap: wrap;
	}
	header :global(.lien) {
		color: #fff;
	}
	.marque {
		font-weight: 700;
		font-size: 1.2rem;
		color: #fff;
		text-decoration: none;
	}
	.espace-nom {
		opacity: 0.8;
		margin-right: auto;
	}
	header select {
		width: auto;
		margin-right: auto;
		padding: 0.3rem 0.5rem;
	}
	.chrono-mini {
		color: #fff;
		font-variant-numeric: tabular-nums;
		font-weight: 600;
		text-decoration: none;
	}
	nav {
		display: flex;
		gap: 0.25rem;
		padding: 0 1rem;
		background: var(--carte);
		border-bottom: 1px solid var(--bord);
		overflow-x: auto;
	}
	nav a {
		padding: 0.75rem 0.9rem;
		color: var(--texte-doux);
		text-decoration: none;
		border-bottom: 3px solid transparent;
		white-space: nowrap;
	}
	nav a[aria-current='page'] {
		color: var(--encre);
		font-weight: 600;
		border-bottom-color: var(--encre);
	}
	main {
		max-width: 1000px;
		margin: 1.5rem auto;
		padding: 0 1rem;
	}
	.centre {
		text-align: center;
		margin: 30vh auto 0;
		max-width: 400px;
	}
	.doux {
		color: var(--texte-doux);
	}
	@media print {
		header,
		nav {
			display: none;
		}
		main {
			margin: 0;
			max-width: none;
			padding: 0;
		}
	}
</style>
