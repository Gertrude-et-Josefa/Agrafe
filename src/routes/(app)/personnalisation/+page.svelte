<script>
	import EditeurFiche from './EditeurFiche.svelte';
	import { fiches, activerPackViticole } from '#lib/fiches.svelte.js';
	import { espaceActif, chargerEspaces } from '#lib/espace.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';

	/** @type {'client' | 'entreprise' | 'packs'} */
	let section = $state('entreprise');
	let erreur = $state('');
	let occupe = $state(false);
	const viticole = $derived(espaceActif()?.pack === 'viticole');

	/** @param {boolean} actif */
	async function basculerViticole(actif) {
		erreur = '';
		occupe = true;
		try {
			await activerPackViticole(actif);
			await chargerEspaces();
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			occupe = false;
		}
	}
</script>

<h1>Personnalisation</h1>

<div class="mise-en-page">
	<nav aria-label="Personnalisation">
		<span class="groupe">Fiches</span>
		<button aria-current={section === 'client' ? 'page' : undefined} onclick={() => (section = 'client')}>Fiche client</button>
		<button aria-current={section === 'entreprise' ? 'page' : undefined} onclick={() => (section = 'entreprise')}>Fiches entreprise</button>
		<span class="groupe">Packs</span>
		<button aria-current={section === 'packs' ? 'page' : undefined} onclick={() => (section = 'packs')}>Pack viticole</button>
		<span class="groupe">Gestion des temps</span>
		<a href="/temps/reglages">Étiquettes et réglages des temps</a>
	</nav>

	<div class="contenu">
		{#if !fiches.pret}
			<p class="doux">Chargement…</p>
		{:else if !fiches.disponible}
			<p class="message erreur">Fiches : la base n'est pas encore à jour (migration 10 à passer dans Supabase).</p>
		{:else if section === 'packs'}
			<section class="carte">
				<h2>Pack viticole</h2>
				<label class="interrupteur">
					<input type="checkbox" checked={viticole} disabled={occupe} onchange={(e) => basculerViticole(e.currentTarget.checked)} />
					{viticole ? 'Activé' : 'Désactivé'}
				</label>
				{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
			</section>
		{:else}
			{#key section}
				<EditeurFiche cible={section} />
			{/key}
		{/if}
	</div>
</div>

<style>
	h1 {
		margin: 0 0 1rem;
	}
	.mise-en-page {
		display: flex;
		flex-wrap: wrap;
		gap: 1.5rem;
		align-items: flex-start;
	}
	nav {
		flex: 1 1 200px;
		max-width: 240px;
		display: flex;
		flex-direction: column;
		gap: 0.25rem;
	}
	.groupe {
		font-size: 0.75rem;
		font-weight: 600;
		color: var(--texte-doux);
		text-transform: uppercase;
		letter-spacing: 0.04em;
		margin: 0.75rem 0 0.15rem;
	}
	nav button,
	nav a {
		font: inherit;
		text-align: left;
		padding: 0.55rem 0.75rem;
		border: 1px solid transparent;
		border-radius: var(--rayon-champ);
		background: none;
		color: var(--petrole);
		text-decoration: none;
		cursor: pointer;
	}
	nav [aria-current='page'] {
		background: var(--carte);
		border-color: var(--citron);
		font-weight: 600;
	}
	.contenu {
		flex: 999 1 520px;
		min-width: 0;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		max-width: 520px;
	}
	.carte h2 {
		margin: 0;
		font-size: 1.2rem;
	}
	.interrupteur {
		display: flex;
		align-items: center;
		gap: 0.6rem;
		font-weight: 500;
	}
	.doux {
		color: var(--texte-doux);
	}
	@media (max-width: 700px) {
		nav {
			max-width: none;
			flex-direction: row;
			flex-wrap: wrap;
		}
		.groupe {
			display: none;
		}
	}
</style>
