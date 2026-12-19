<script>
	import Chargement from '#lib/Chargement.svelte';
	import '#lib/reglages-visuels.css';
	import { goto } from '$app/navigation';
	import { page } from '$app/state';
	import { auth } from '#lib/session.svelte.js';
	import { miseAJour, surveillerMisesAJour } from '#lib/miseajour.svelte.js';
	import FenetreMiseAJour from '#lib/FenetreMiseAJour.svelte';
	import Confirmation from '#lib/Confirmation.svelte';
	import { activerChampsNotes } from '#lib/champsNotes.js';

	/** @type {{children: import('svelte').Snippet}} */
	let { children } = $props();

	// Pages accessibles sans être connecté
	const PAGES_PUBLIQUES = ['/connexion', '/nouveau-mot-de-passe'];

	// Rend l'application installable (Dock sur Mac, écran d'accueil sur téléphone)
	if ('serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(() => {});

	surveillerMisesAJour();
	activerChampsNotes();

	// Après une mise en ligne, une page restée ouverte cherche d'anciens morceaux de l'application
	// (lecture des PDF, des images…) : on recharge une fois pour prendre la nouvelle version.
	window.addEventListener('vite:preloadError', (ev) => {
		try {
			if (sessionStorage.getItem('agrafe-rechargement') === String(Math.floor(Date.now() / 60000))) return;
			sessionStorage.setItem('agrafe-rechargement', String(Math.floor(Date.now() / 60000)));
		} catch {
			/* stockage indisponible */
		}
		ev.preventDefault();
		location.reload();
	});

	$effect(() => {
		if (!auth.pret) return;
		const chemin = page.url.pathname;
		if (auth.recuperation && chemin !== '/nouveau-mot-de-passe') {
			goto('/nouveau-mot-de-passe');
		} else if (!auth.session && !PAGES_PUBLIQUES.includes(chemin)) {
			// On garde la page demandée (ex. /temps?chrono=1 du raccourci) pour y revenir après la connexion
			try {
				sessionStorage.setItem('agrafe.apresConnexion', chemin + page.url.search);
			} catch {
				// stockage indisponible
			}
			goto('/connexion');
		} else if (auth.session && !auth.recuperation && chemin === '/connexion') {
			let suite = '/';
			try {
				suite = sessionStorage.getItem('agrafe.apresConnexion') || '/';
				sessionStorage.removeItem('agrafe.apresConnexion');
			} catch {
				// stockage indisponible
			}
			goto(suite);
		}
	});
</script>

<Confirmation />

{#if miseAJour.disponible && !miseAJour.reportee && !PAGES_PUBLIQUES.includes(page.url.pathname)}
	<FenetreMiseAJour />
{/if}

{#if auth.pret}
	{@render children()}
{:else}
	<div class="plein-ecran"><Chargement /></div>
{/if}

<style>
	.plein-ecran {
		min-height: 80vh;
		display: grid;
		place-items: center;
	}
	:global(:root) {
		font-family: var(--police-texte);
		color: var(--texte);
		background: var(--fond);
		line-height: 1.5;
	}
	:global(*) {
		box-sizing: border-box;
	}
	:global(body) {
		margin: 0;
		min-height: 100vh;
	}
	:global(h1, h2, h3) {
		font-family: var(--police-titre);
		color: var(--encre);
		letter-spacing: -0.01em;
	}
	:global(label) {
		display: block;
		font-weight: 600;
		font-size: 0.9rem;
		margin: 1rem 0 0.35rem;
	}
	:global(input, select, textarea) {
		width: 100%;
		font: inherit;
		padding: 0.65rem 0.8rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: #fff;
		color: var(--texte);
	}
	/* Notes : plus petites, et elles s'allongent avec le texte jusqu'à une limite */
	:global(textarea) {
		font-size: 0.92rem;
		line-height: 1.45;
		field-sizing: content;
		min-height: 6.5rem;
		max-height: 22rem;
		overflow-y: auto;
		resize: vertical;
	}
	/* iPhone : 16 px minimum dans les champs, sinon Safari zoome à la saisie */
	@media (max-width: 900px) {
		:global(input, select, textarea) {
			font-size: 16px !important;
		}
	}
	/* Cases à cocher aux couleurs de la charte */
	/* Dates : couleurs de la charte (Safari les teinte en bleu sinon) */
	:global(input[type='date'], input[type='time'], input[type='datetime-local']) {
		accent-color: var(--corail);
	}
	:global(input::-webkit-datetime-edit-day-field),
	:global(input::-webkit-datetime-edit-month-field),
	:global(input::-webkit-datetime-edit-year-field),
	:global(input::-webkit-datetime-edit-hour-field),
	:global(input::-webkit-datetime-edit-minute-field) {
		color: var(--corail);
		border-radius: 4px;
	}
	:global(input::-webkit-datetime-edit-day-field:focus),
	:global(input::-webkit-datetime-edit-month-field:focus),
	:global(input::-webkit-datetime-edit-year-field:focus),
	:global(input::-webkit-datetime-edit-hour-field:focus),
	:global(input::-webkit-datetime-edit-minute-field:focus) {
		background: var(--corail);
		color: var(--carte);
	}
	/* iPhone et iPad : une date vide s'affiche comme une case blanche ; on y écrit « Échéance » */
	@supports (-webkit-touch-callout: none) {
		:global(input.date-vide-ios.vide::before) {
			content: attr(data-indication);
			color: var(--texte-doux);
		}
		:global(input.date-vide-ios.vide:focus::before) {
			content: '';
		}
	}
	:global(input::-webkit-calendar-picker-indicator) {
		cursor: pointer;
	}
	:global(input[type='checkbox']) {
		appearance: none;
		-webkit-appearance: none;
		flex: none;
		width: 1.15rem;
		height: 1.15rem;
		min-width: 1.15rem;
		min-height: 1.15rem;
		padding: 0;
		margin: 0;
		border: 1.5px solid var(--petrole);
		border-radius: 5px;
		background: var(--carte);
		display: inline-grid;
		place-content: center;
		vertical-align: middle;
		cursor: pointer;
		transition: background 0.12s ease;
	}
	:global(input[type='checkbox']::after) {
		content: '';
		width: 0.32rem;
		height: 0.6rem;
		border: solid var(--petrole);
		border-width: 0 2px 2px 0;
		transform: rotate(45deg) translate(-1px, -1px) scale(0);
		transition: transform 0.12s ease;
	}
	:global(input[type='checkbox']:checked) {
		background: var(--citron);
	}
	:global(input[type='checkbox']:checked::after) {
		transform: rotate(45deg) translate(-1px, -1px) scale(1);
	}
	:global(input[type='checkbox']:disabled) {
		opacity: 0.5;
		cursor: default;
	}
	:global(input:focus-visible, select:focus-visible, textarea:focus-visible, button:focus-visible, a:focus-visible) {
		outline: 2px solid var(--focus);
		outline-offset: 2px;
	}
	:global(.bouton) {
		display: inline-flex;
		align-items: center;
		justify-content: center;
		gap: 0.4rem;
		font: inherit;
		font-weight: 600;
		padding: 0.7rem 1.1rem;
		border-radius: var(--rayon-champ);
		border: 1px solid var(--action);
		background: var(--action);
		color: var(--action-texte);
		cursor: pointer;
		text-decoration: none;
	}
	:global(.bouton.secondaire) {
		background: transparent;
		border-color: var(--accent);
		color: var(--accent);
	}
	:global(.bouton:disabled) {
		opacity: 0.6;
		cursor: wait;
	}
	:global(.lien) {
		background: none;
		border: 0;
		padding: 0;
		font: inherit;
		color: var(--accent);
		text-decoration: underline;
		cursor: pointer;
	}
	:global(.message) {
		margin: 1rem 0 0;
		padding: 0.7rem 0.9rem;
		border-radius: var(--rayon-champ);
		font-size: 0.95rem;
	}
	:global(.message.erreur) {
		background: var(--erreur-fond);
		color: var(--erreur);
	}
	:global(.message.succes) {
		background: var(--succes-fond);
		color: var(--succes);
	}
	:global(.visuellement-cache) {
		position: absolute;
		width: 1px;
		height: 1px;
		overflow: hidden;
		clip: rect(0 0 0 0);
		white-space: nowrap;
	}
	.chargement {
		text-align: center;
		margin-top: 30vh;
		color: var(--texte-doux);
	}
</style>
