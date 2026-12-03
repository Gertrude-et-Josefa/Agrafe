<script>
	import { supabase } from '#lib/supabase.js';
	import { chargerEspaces, choisirEspace } from '#lib/espace.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';

	/** @type {{ premier?: boolean, annuler?: () => void }} */
	let { premier = false, annuler } = $props();

	/** @type {'prestataire' | 'entreprise'} */
	let type = $state('prestataire');
	let nom = $state('');
	let packViticole = $state(true);
	let occupe = $state(false);
	let erreur = $state('');

	/** @param {SubmitEvent} e */
	async function creer(e) {
		e.preventDefault();
		occupe = true;
		erreur = '';
		const { data, error } = await supabase.rpc('creer_espace', {
			p_type: type,
			p_nom: nom.trim(),
			p_pack: packViticole ? 'viticole' : null
		});
		if (error) {
			occupe = false;
			erreur = messageErreur(error);
			return;
		}
		await chargerEspaces();
		choisirEspace(data);
		occupe = false;
	}
</script>

<section class="carte">
	<h1>{premier ? 'Bienvenue sur Agrafe' : 'Nouvel espace'}</h1>
	<p class="doux">{premier ? 'Pour commencer, créez votre espace.' : 'Un même compte peut accéder à plusieurs espaces.'}</p>
	<form onsubmit={creer}>
		<fieldset>
			<legend>Vous êtes</legend>
			<label class="choix">
				<input type="radio" bind:group={type} value="prestataire" />
				<span><strong>Un prestataire</strong><br /><small>Vous réalisez des tâches pour vos clients</small></span>
			</label>
			<label class="choix">
				<input type="radio" bind:group={type} value="entreprise" />
				<span><strong>Une entreprise</strong><br /><small>Vous confiez des tâches à un prestataire</small></span>
			</label>
		</fieldset>

		<label for="nom-espace">Nom de l'espace</label>
		<input id="nom-espace" bind:value={nom} required />

		<label class="case">
			<input type="checkbox" bind:checked={packViticole} />
			Activer le pack viticole
		</label>

		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

		<div class="actions">
			{#if annuler}<button type="button" class="bouton secondaire" onclick={annuler}>Annuler</button>{/if}
			<button class="bouton" type="submit" disabled={occupe}>{occupe ? 'Création…' : "Créer l'espace"}</button>
		</div>
	</form>
</section>

<style>
	.carte {
		max-width: 560px;
		margin: 3rem auto;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.75rem;
	}
	h1 {
		margin: 0 0 0.25rem;
		color: var(--encre);
	}
	.doux,
	small {
		color: var(--texte-doux);
	}
	fieldset {
		border: 0;
		padding: 0;
		margin: 1rem 0 0;
		display: grid;
		gap: 0.5rem;
	}
	legend {
		font-weight: 600;
		font-size: 0.9rem;
		margin-bottom: 0.35rem;
	}
	.choix,
	.case {
		display: flex;
		gap: 0.6rem;
		align-items: flex-start;
		font-weight: 400;
		margin: 0;
	}
	.choix {
		border: 1px solid var(--bord);
		border-radius: 8px;
		padding: 0.75rem;
		cursor: pointer;
	}
	.choix:has(input:checked) {
		border-color: var(--accent);
		background: var(--accent-clair);
	}
	.case {
		margin-top: 1rem;
	}
	.choix input,
	.case input {
		width: auto;
		margin-top: 0.3rem;
	}
	.actions {
		display: flex;
		justify-content: flex-end;
		gap: 0.5rem;
		margin-top: 1.5rem;
	}
</style>
