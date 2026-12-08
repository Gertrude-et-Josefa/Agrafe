<script>
	import { page } from '$app/state';
	import { auth, deconnexion } from '#lib/session.svelte.js';
	import { espaces, espaceActif, chargerEspaces, choisirEspace } from '#lib/espace.svelte.js';
	import { chargerReferentiel } from '#lib/referentiel.svelte.js';
	import { chrono, chargerChrono, demarrer } from '#lib/chrono.svelte.js';
	import { goto } from '$app/navigation';
	import { secondes, hms } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import CreationEspace from '#lib/CreationEspace.svelte';
	import { VERSION } from '#lib/version.js';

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

	// Bouton + (et raccourci ?chrono=1) : démarre le chrono tout de suite, depuis n'importe quelle page
	let demarrage = $state(false);
	async function demarrerSuivi() {
		if (demarrage || !espaces.actifId) return;
		demarrage = true;
		try {
			await demarrer(espaces.actifId);
			chrono.saisie = true;
			await goto('/temps', { replaceState: page.url.searchParams.has('chrono') });
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			demarrage = false;
		}
	}
	$effect(() => {
		if (pret && espaces.actifId && page.url.searchParams.has('chrono')) demarrerSuivi();
	});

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
	<div class="cadre">
		<aside class="navigation">
			<a href="/temps" class="logo"><img src="/marque/logo-horizontal-fond-fonce.png" alt="Agrafe" /></a>

			{#if espaces.liste.length > 1}
				<select class="espace" aria-label="Espace" value={espaces.actifId} onchange={(e) => choisirEspace(e.currentTarget.value)}>
					{#each espaces.liste as esp (esp.id)}<option value={esp.id}>{esp.nom}</option>{/each}
				</select>
			{:else}
				<span class="espace">{actif.nom}</span>
			{/if}

			<nav aria-label="Menu principal">
				{#each MENU as m (m.href)}
					<a href={m.href} aria-current={page.url.pathname === m.href || page.url.pathname.startsWith(m.href + '/') ? 'page' : undefined}>{m.libelle}</a>
				{/each}
			</nav>

			{#if chrono.enCours && page.url.pathname !== '/temps'}
				<a href="/temps" class="chrono-mini" aria-label="Chrono en cours, revenir au chrono">● {hms(secondes(chrono.enCours.debut, new Date(chrono.maintenant)))}</a>
			{/if}

			<button class="lien deconnexion" onclick={deconnexion}>Se déconnecter</button>
			<span class="version">version {VERSION}</span>
		</aside>

		<main>
			{@render children()}
		</main>
	</div>

	<button class="plus rond" aria-label="Démarrer le chrono" disabled={demarrage} onclick={demarrerSuivi}>+</button>
{/if}

<style>
	/* Navigation latérale sur ordinateur, barre du haut sur téléphone */
	.cadre {
		display: grid;
		grid-template-columns: 240px 1fr;
		min-height: 100vh;
	}
	.navigation {
		position: sticky;
		top: 0;
		height: 100vh;
		display: flex;
		flex-direction: column;
		gap: 0.25rem;
		padding: 1.25rem 0.9rem;
		background: var(--navigation);
		color: var(--navigation-texte);
	}
	.logo {
		display: block;
		padding: 0 0.5rem 0.75rem;
	}
	.logo img {
		display: block;
		width: 150px;
		height: auto;
	}
	.espace {
		margin: 0 0 1rem;
		padding: 0 0.5rem;
		font-size: 0.9rem;
		opacity: 0.85;
	}
	select.espace {
		width: auto;
		padding: 0.35rem 0.5rem;
		background: transparent;
		color: inherit;
		border-color: rgb(255 255 255 / 0.25);
	}
	select.espace option {
		color: var(--texte);
	}
	nav {
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
	}
	nav a {
		padding: 0.6rem 0.75rem;
		border-radius: var(--rayon-champ);
		color: var(--navigation-texte);
		text-decoration: none;
		font-weight: 500;
	}
	nav a:hover {
		background: rgb(255 255 255 / 0.07);
		color: #fff;
	}
	nav a[aria-current='page'] {
		background: var(--navigation-actif);
		color: var(--petrole);
		font-weight: 600;
	}
	.chrono-mini {
		margin-top: 1rem;
		padding: 0.55rem 0.75rem;
		border-radius: var(--rayon-champ);
		border: 1px solid var(--citron);
		color: var(--citron);
		font-family: var(--police-titre);
		font-variant-numeric: tabular-nums;
		font-weight: 600;
		text-decoration: none;
	}
	.deconnexion {
		margin-top: auto;
		align-self: flex-start;
		padding: 0.5rem;
		color: var(--navigation-texte);
		font-size: 0.9rem;
	}
	.version {
		padding: 0 0.5rem;
		font-size: 0.75rem;
		opacity: 0.6;
	}
	main {
		width: 100%;
		max-width: 1040px;
		margin: 0 auto;
		padding: 2rem 1.5rem 3rem;
	}
	.centre {
		text-align: center;
		margin: 30vh auto 0;
		max-width: 400px;
	}
	.doux {
		color: var(--texte-doux);
	}
	.plus {
		position: fixed;
		right: 1.5rem;
		bottom: 1.5rem;
		z-index: 16;
	}
	.rond {
		width: 3.5rem;
		height: 3.5rem;
		border-radius: 50%;
		border: 0;
		background: var(--citron);
		color: var(--petrole);
		font-size: 2rem;
		line-height: 1;
		cursor: pointer;
		box-shadow: 0 4px 14px rgb(3 45 50 / 0.25);
	}
	.rond:hover {
		transform: scale(1.05);
	}
	@media (max-width: 900px) {
		.cadre {
			display: block;
		}
		.navigation {
			position: static;
			height: auto;
			flex-direction: row;
			flex-wrap: wrap;
			align-items: center;
			gap: 0.5rem 1rem;
			padding: 0.75rem 1rem;
		}
		.logo {
			padding: 0;
		}
		.logo img {
			width: 110px;
		}
		.espace {
			margin: 0;
		}
		nav {
			order: 10;
			flex-basis: 100%;
			flex-direction: row;
			overflow-x: auto;
		}
		nav a {
			white-space: nowrap;
		}
		.chrono-mini {
			margin: 0 0 0 auto;
		}
		.deconnexion,
		.version {
			display: none;
		}
		main {
			padding: 1.25rem 1rem 2.5rem;
		}
	}
	@media print {
		.navigation,
		.plus {
			display: none;
		}
		.cadre {
			display: block;
		}
		main {
			margin: 0;
			max-width: none;
			padding: 0;
		}
	}
</style>
