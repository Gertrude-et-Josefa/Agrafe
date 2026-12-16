<script>
	import Chargement from '#lib/Chargement.svelte';
	import QuestionArret from '#lib/QuestionArret.svelte';
	import { page } from '$app/state';
	import { supabase } from '#lib/supabase.js';
	import { auth, deconnexion } from '#lib/session.svelte.js';
	import { espaces, espaceActif, chargerEspaces, choisirEspace } from '#lib/espace.svelte.js';
	import { chargerReferentiel } from '#lib/referentiel.svelte.js';
	import { chargerFiches } from '#lib/fiches.svelte.js';
	import { chargerTaches } from '#lib/taches.svelte.js';
	import { chargerSuivi } from '#lib/suivi.svelte.js';
	import { chargerBase } from '#lib/base.svelte.js';
	import Composeur from '#lib/Composeur.svelte';
	import { chrono, chargerChrono, demarrer, annulerRemplacement, reprendre } from '#lib/chrono.svelte.js';
	import { goto } from '$app/navigation';
	import { secondes, hms } from '#lib/duree.js';
	import { nomClient, ref } from '#lib/referentiel.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import CreationEspace from '#lib/CreationEspace.svelte';
	import { VERSION } from '#lib/version.js';
	import { ouvrirClavier } from '#lib/clavier.js';
	import { enregistrement } from '#lib/enregistrement.svelte.js';
	import { couleurClient, initiales, illustrationClient } from '#lib/couleurs.js';

	/** @type {{children: import('svelte').Snippet}} */
	let { children } = $props();

	let erreur = $state('');
	let pret = $state(false);
	let actif = $derived(espaceActif());
	let admin = $state(false);
	$effect(() => {
		supabase.rpc('est_administrateur').then(({ data }) => (admin = !!data));
	});

	// Bulle de l'entreprise liée au chrono en cours
	const entrepriseChrono = $derived.by(() => {
		const id = chrono.enCours?.entreprise_id;
		return id ? (ref.entreprises.find((e) => e.id === id) ?? null) : null;
	});

	const MENU = $derived([
		{ href: '/accueil', libelle: 'Accueil' },
		{ href: '/taches', libelle: 'Tâches' },
		{ href: '/temps', libelle: 'Gestion des temps' },
		{ href: '/clients', libelle: 'Clients' },
		{ href: '/partenaires', libelle: 'Partenaires' },
		{ href: '/documents', libelle: 'Référentiel' },
		...(actif?.pack === 'viticole' ? [{ href: '/base', libelle: 'Base de données' }] : []),
		{ href: '/personnalisation', libelle: 'Personnalisation' },
		{ href: '/prestataire', libelle: 'Espace prestataire' },
		{ href: '/reglages', libelle: 'Mon compte' },
		...(admin
			? [
					{ titre: 'Administrateur', href: '#admin', libelle: '' },
					{ href: '/administration', libelle: 'Espaces et packs' },
					{ href: '/administration/referentiel', libelle: 'Référentiel' }
				]
			: [])
	]);

	// Bouton + (et raccourci ?chrono=1) : démarre le chrono tout de suite, depuis n'importe quelle page
	let demarrage = $state(false);
	let noteRapide = $state(false);
	// Un chrono tourne déjà : on demande avant de l'arrêter
	let confirmerNouveau = $state(false);
	async function demarrerSuivi(confirme = false) {
		if (demarrage || !espaces.actifId) return;
		if (chrono.enCours && !confirme) {
			confirmerNouveau = true;
			return;
		}
		confirmerNouveau = false;
		ouvrirClavier();
		demarrage = true;
		try {
			await demarrer(espaces.actifId);
			// La navigation remet le focus en haut de page : on navigue d'abord, puis on place le curseur
			await goto('/temps', { replaceState: page.url.searchParams.has('chrono') });
			chrono.saisie = true;
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			demarrage = false;
		}
	}
	// Raccourci (widget, icône) : si un chrono tourne déjà, on l'affiche simplement, sans en démarrer un autre
	async function ouvrirDepuisRaccourci() {
		if (demarrage || !espaces.actifId) return;
		demarrage = true;
		try {
			await chargerChrono(espaces.actifId);
		} catch {
			// on tente quand même
		}
		demarrage = false;
		if (chrono.enCours || chrono.pause) {
			await goto('/temps', { replaceState: true });
			chrono.saisie = !!chrono.enCours;
		} else {
			await demarrerSuivi();
		}
	}
	$effect(() => {
		if (pret && espaces.actifId && page.url.searchParams.has('chrono')) ouvrirDepuisRaccourci();
	});

	// Le message « chrono précédent arrêté » disparaît après 8 secondes
	$effect(() => {
		if (!chrono.remplace) return;
		const t = setTimeout(() => (chrono.remplace = null), 8000);
		return () => clearTimeout(t);
	});

	// Raccourci clavier : Option + Maj + C (Alt + Maj + C) démarre le chrono
	/** @param {KeyboardEvent} e */
	function raccourci(e) {
		if (e.altKey && e.shiftKey && e.code === 'KeyC') {
			e.preventDefault();
			demarrerSuivi();
		}
	}

	// Compte en cours de suppression : on propose d'annuler
	/** @type {string | null} */
	let suppressionLe = $state(null);
	async function verifierSuppression() {
		const { data } = await supabase.from('profils').select('suppression_demandee_le').eq('id', auth.session?.user?.id).maybeSingle();
		suppressionLe = data?.suppression_demandee_le ?? null;
	}
	async function annulerSuppression() {
		const { error } = await supabase.from('profils').update({ suppression_demandee_le: null }).eq('id', auth.session?.user?.id);
		if (error) erreur = messageErreur(error);
		else suppressionLe = null;
	}

	async function initialiser() {
		try {
			await chargerEspaces();
			verifierSuppression().catch(() => {});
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
		// Module Fiches : chargé à part, pour ne jamais gêner la gestion des temps
		chargerFiches(id).catch(() => {});
		chargerTaches(id).catch(() => {});
		chargerSuivi(id).catch(() => {});
		chargerBase(id).catch(() => {});
	});

	// Au retour sur l'onglet, on relit le chrono (il a pu être arrêté ailleurs)
	function auRetour() {
		if (document.visibilityState === 'visible' && espaces.actifId) chargerChrono(espaces.actifId).catch(() => {});
	}

	if (auth.session) initialiser();
</script>

<svelte:document onvisibilitychange={auRetour} onkeydown={raccourci} />

{#if erreur}
	<p class="message erreur centre" role="alert">{erreur}</p>
{:else if !pret}
	<div class="plein-ecran"><Chargement /></div>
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
					{#if 'titre' in m}
						<p class="titre-menu">{m.titre}</p>
					{:else}
						<a
							href={m.href}
							aria-current={page.url.pathname === m.href || (page.url.pathname.startsWith(m.href + '/') && !MENU.some((x) => x.href !== m.href && x.href.startsWith(m.href + '/') && page.url.pathname.startsWith(x.href))) ? 'page' : undefined}
							>{m.libelle}</a
						>
					{/if}
				{/each}
			</nav>

			{#if chrono.enCours && page.url.pathname !== '/temps'}
				<a href="/temps" class="chrono-mini" aria-label="Chrono en cours, revenir au chrono">● {hms(secondes(chrono.enCours.debut, new Date(chrono.maintenant)))}</a>
			{/if}
			{#if entrepriseChrono}
				{#key entrepriseChrono.id}
					<a class="bulle-chrono" href="/clients/{entrepriseChrono.client_id}?onglet={entrepriseChrono.id}" title={entrepriseChrono.nom}>
						{#if illustrationClient(entrepriseChrono.client_id)}
							<img class="bulle-rond" src={illustrationClient(entrepriseChrono.client_id)} alt="" />
						{:else}
							<span class="bulle-rond" style:background={couleurClient(entrepriseChrono.client_id)}>{initiales(entrepriseChrono.nom)}</span>
						{/if}
						<span class="bulle-nom">{entrepriseChrono.nom}</span>
					</a>
				{/key}
			{/if}

			<button class="lien deconnexion" onclick={deconnexion}>Se déconnecter</button>
			<span class="version">version {VERSION}</span>
		</aside>

		<main>
			{#if suppressionLe}
				<p class="message erreur bandeau">
					Suppression du compte prévue le {new Date(new Date(suppressionLe).getTime() + 30 * 86400000).toLocaleDateString('fr-FR')}.
					<button class="lien" onclick={annulerSuppression}>Annuler la suppression</button>
				</p>
			{/if}
			{@render children()}
		</main>
	</div>

	<div class="etat-enregistrement" class:erreur={enregistrement.erreur && !enregistrement.enCours} role="status" aria-live="polite">
		{#if enregistrement.enCours}<span class="tourne" aria-hidden="true">🔃</span> Enregistrement…
		{:else if enregistrement.erreur}⚠ Non enregistré
		{:else}✓ Enregistré{/if}
	</div>

	{#if chrono.reprise}
		<div class="annulation" role="alertdialog" aria-label="Reprendre le chrono">
			Reprendre le chrono {chrono.reprise.client_id ? `de ${nomClient(chrono.reprise.client_id)}` : 'précédent'} ?
			<button class="lien" onclick={() => reprendre().catch((e) => (erreur = messageErreur(e)))}>Reprendre</button>
			<button class="lien" onclick={() => (chrono.reprise = null)}>Non</button>
		</div>
	{/if}

	{#if confirmerNouveau && chrono.enCours}
		<div class="annulation" role="alertdialog" aria-label="Nouveau chrono">
			Un chrono tourne déjà{chrono.enCours.client_id ? ` (${nomClient(chrono.enCours.client_id)})` : ''}. L'arrêter et en démarrer un nouveau ?
			<button class="lien" onclick={() => demarrerSuivi(true)}>Oui</button>
			<button class="lien" onclick={() => (confirmerNouveau = false)}>Non</button>
		</div>
	{/if}

	{#if chrono.remplace}
		<div class="annulation" role="status">
			Chrono précédent arrêté
			<button class="lien" onclick={() => annulerRemplacement().catch((e) => (erreur = messageErreur(e)))}>Annuler</button>
		</div>
	{/if}

	{#if noteRapide}
		<section class="note-rapide" role="dialog" aria-label="Note rapide">
			<Composeur compact entrepriseId={page.params.id && page.url.searchParams.get('onglet') && ref.entreprises.some((e) => e.id === page.url.searchParams.get('onglet')) ? page.url.searchParams.get('onglet') : null} ondepose={() => (noteRapide = false)} />
		</section>
	{/if}
	<button class="note rond" class:ouverte={noteRapide} title="Note rapide" aria-label="Note rapide" aria-expanded={noteRapide} onclick={() => (noteRapide = !noteRapide)}>
		<svg viewBox="0 0 24 24" width="24" height="24" aria-hidden="true"><path d="M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" /></svg>
	</button>
	<button class="plus rond" title="Démarrer le chrono (⌥⇧C)" aria-label="Démarrer le chrono" disabled={demarrage} onclick={() => demarrerSuivi()}>+</button>
{/if}

<QuestionArret />

<style>
	.plein-ecran {
		min-height: 80vh;
		display: grid;
		place-items: center;
	}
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
	.titre-menu {
		margin: 1rem 0 0.2rem;
		padding: 0 0.75rem;
		font-size: 0.75rem;
		letter-spacing: 0.06em;
		text-transform: uppercase;
		color: var(--navigation-texte);
		opacity: 0.7;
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
	.bulle-chrono {
		margin-top: 1.25rem;
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: 0.6rem;
		text-decoration: none;
		animation: bulle-arrivee 0.45s cubic-bezier(0.34, 1.56, 0.64, 1);
	}
	img.bulle-rond {
		display: block;
		object-fit: cover;
	}
	.bulle-rond {
		width: 96px;
		height: 96px;
		border-radius: 50%;
		display: grid;
		place-items: center;
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.9rem;
		color: var(--client-texte);
		box-shadow:
			0 0 0 4px rgb(255 255 255 / 0.08),
			0 0 0 8px rgb(255 255 255 / 0.04),
			0 10px 24px rgb(0 0 0 / 0.35);
		transition: transform 0.2s;
	}
	.bulle-chrono:hover .bulle-rond {
		transform: scale(1.05);
	}
	.bulle-nom {
		max-width: 100%;
		text-align: center;
		color: #fff;
		font-weight: 600;
		font-size: 0.95rem;
		line-height: 1.25;
		display: -webkit-box;
		-webkit-line-clamp: 2;
		line-clamp: 2;
		-webkit-box-orient: vertical;
		overflow: hidden;
	}
	@keyframes bulle-arrivee {
		from {
			opacity: 0;
			transform: scale(0.6);
		}
	}
	@media (prefers-reduced-motion: reduce) {
		.bulle-chrono {
			animation: none;
		}
	}
	.deconnexion {
		margin-top: auto;
		align-self: flex-start;
		padding: 0.5rem;
		color: var(--navigation-texte);
		font-size: 0.9rem;
	}
	.bandeau {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem 1rem;
		margin: 0 0 1rem;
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
		padding: 2rem 1.5rem 9rem;
	}
	.centre {
		text-align: center;
		margin: 30vh auto 0;
		max-width: 400px;
	}
	.doux {
		color: var(--texte-doux);
	}
	.etat-enregistrement {
		position: fixed;
		top: 0.75rem;
		right: 1rem;
		z-index: 16;
		display: inline-flex;
		align-items: center;
		gap: 0.3rem;
		padding: 0.25rem 0.7rem;
		border-radius: 999px;
		font-size: 0.8rem;
		font-weight: 600;
		color: var(--petrole);
		background: var(--carte);
		border: 1px solid var(--bord);
		box-shadow: var(--ombre);
	}
	.etat-enregistrement.erreur {
		color: var(--erreur);
		border-color: var(--corail);
	}
	.tourne {
		display: inline-block;
		animation: tourner 1s linear infinite;
	}
	@keyframes tourner {
		to {
			transform: rotate(360deg);
		}
	}
	.annulation {
		position: fixed;
		left: 50%;
		bottom: 1.5rem;
		transform: translateX(-50%);
		z-index: 30;
		display: flex;
		gap: 1rem;
		align-items: center;
		white-space: nowrap;
		padding: 0.55rem 1.1rem;
		border-radius: 999px;
		background: var(--petrole);
		color: #fff;
	}
	.annulation .lien {
		color: #fff;
		font-weight: 600;
	}
	.plus {
		position: fixed;
		right: 1.5rem;
		bottom: 1.5rem;
		z-index: 16;
		background: var(--corail) !important;
		color: var(--petrole) !important;
	}
	.note {
		position: fixed;
		right: 1.75rem;
		bottom: 5.75rem;
		z-index: 16;
		width: 3rem !important;
		height: 3rem !important;
		display: grid;
		place-items: center;
		background: var(--carte) !important;
		border: 1px solid var(--bord) !important;
	}
	.note.ouverte {
		background: var(--accent-clair) !important;
	}
	.note-rapide {
		position: fixed;
		right: 1.5rem;
		bottom: 9.5rem;
		z-index: 17;
		width: min(380px, calc(100vw - 2rem));
		max-height: calc(100vh - 11rem);
		overflow: auto;
		padding: 1rem;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: var(--ombre);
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
			gap: 0.75rem 1rem;
			padding: 1rem 1rem 0.75rem;
		}
		.logo {
			padding: 0;
		}
		.logo img {
			width: 140px;
		}
		.espace {
			margin: 0;
		}
		nav {
			order: 10;
			flex-basis: 100%;
			min-width: 0;
			max-width: 100%;
			flex-direction: row;
			overflow-x: auto;
			scrollbar-width: none;
		}
		nav a {
			white-space: nowrap;
		}
		.titre-menu {
			display: none;
		}
		.chrono-mini {
			margin: 0 0 0 auto;
		}
		.bulle-chrono {
			margin: 0;
		}
		.bulle-rond {
			width: 38px;
			height: 38px;
			font-size: 0.85rem;
			box-shadow: 0 0 0 3px rgb(255 255 255 / 0.1);
		}
		.bulle-nom {
			display: none;
		}
		.deconnexion,
		.version {
			display: none;
		}
		main {
			padding: 1.25rem 1rem 9rem;
		}
	}
	@media print {
		.navigation,
		.etat-enregistrement,
		.note,
		.note-rapide,
		.plus {
			display: none;
		}
		/* sans hauteur minimale, sinon une page blanche s'ajoute à l'impression */
		.cadre {
			display: block;
			min-height: 0;
		}
		:global(body) {
			min-height: 0;
		}
		main {
			margin: 0;
			max-width: none;
			padding: 0;
		}
	}
</style>
