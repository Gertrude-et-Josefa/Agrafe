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

	// Bouton + : démarrer un suivi depuis n'importe quelle page
	let menuPlus = $state(false);
	async function demarrerSuivi() {
		menuPlus = false;
		try {
			await demarrer(/** @type {string} */ (espaces.actifId));
			chrono.saisie = true;
			if (page.url.pathname !== '/temps') await goto('/temps');
		} catch (e) {
			erreur = messageErreur(e);
		}
	}
	/** @param {string} quoi */
	function ouvrirSaisie(quoi) {
		menuPlus = false;
		goto(`/temps?${quoi}=1`);
	}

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
		</aside>

		<main>
			{@render children()}
		</main>
	</div>

	<div class="plus">
		{#if menuPlus}
			<div class="menu-plus" role="menu">
				<button role="menuitem" onclick={demarrerSuivi}>▶ {chrono.enCours ? 'Nouveau chrono' : 'Démarrer le chrono'}</button>
				<button role="menuitem" onclick={() => ouvrirSaisie('appel')}>📞 Ajouter un appel</button>
				<button role="menuitem" onclick={() => ouvrirSaisie('ajout')}>+ Ajouter un temps</button>
			</div>
		{/if}
		<button class="rond" aria-label="Nouveau suivi" aria-expanded={menuPlus} onclick={() => (menuPlus = !menuPlus)}>
			<span class:ouvert={menuPlus}>+</span>
		</button>
	</div>
	{#if menuPlus}<div class="voile" role="presentation" onclick={() => (menuPlus = false)}></div>{/if}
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
		display: flex;
		flex-direction: column;
		align-items: flex-end;
		gap: 0.6rem;
	}
	.voile {
		position: fixed;
		inset: 0;
		z-index: 15;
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
		display: grid;
		place-items: center;
	}
	.rond span {
		display: block;
		transition: transform 0.15s ease;
	}
	.rond span.ouvert {
		transform: rotate(45deg);
	}
	.menu-plus {
		display: flex;
		flex-direction: column;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: 0 6px 20px rgb(3 45 50 / 0.15);
		padding: 0.3rem;
		min-width: 13rem;
	}
	.menu-plus button {
		font: inherit;
		text-align: left;
		background: none;
		border: 0;
		padding: 0.6rem 0.8rem;
		border-radius: var(--rayon-champ);
		color: var(--texte);
		cursor: pointer;
	}
	.menu-plus button:hover {
		background: var(--accent-clair);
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
		.deconnexion {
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
