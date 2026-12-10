<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { statutsActifs, creerStatut, modifierTache } from '#lib/taches.svelte.js';

	let erreur = $state('');
	let nouveauStatut = $state('');
	/** @type {string | null} */
	let renommage = $state(null);
	let nomRenomme = $state('');

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}
</script>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
<section class="carte etroite">
	<ul class="liste">
		{#each statutsActifs() as s (s.id)}
			<li class="statut">
				{#if renommage === s.id}
					<form class="saisie" onsubmit={(e) => (e.preventDefault(), nomRenomme.trim() && agir(async () => { await modifierTache('statuts_taches', s.id, { nom: nomRenomme.trim() }); renommage = null; }))}>
						<label for="ren-st" class="visuellement-cache">Nom du statut</label>
						<input id="ren-st" bind:value={nomRenomme} />
						<button class="bouton" type="submit">OK</button>
						<button class="lien" type="button" onclick={() => (renommage = null)}>Annuler</button>
					</form>
				{:else}
					<span>{s.nom}</span>
					<button class="lien" onclick={() => ((renommage = s.id), (nomRenomme = s.nom))}>Renommer</button>
					{#if !s.cle}
						<button class="lien" onclick={() => agir(() => modifierTache('statuts_taches', s.id, { archived_at: new Date().toISOString() }))}>Archiver</button>
					{/if}
				{/if}
			</li>
		{/each}
	</ul>
	<form class="saisie" onsubmit={(e) => (e.preventDefault(), nouveauStatut.trim() && agir(async () => { await creerStatut(nouveauStatut); nouveauStatut = ''; }))}>
		<label for="nv-st" class="visuellement-cache">Nouveau statut</label>
		<input id="nv-st" bind:value={nouveauStatut} placeholder="Nouveau statut" />
		<button class="bouton secondaire" type="submit" disabled={!nouveauStatut.trim()}>Ajouter</button>
	</form>
</section>

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	.carte.etroite {
		max-width: 520px;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.statut {
		display: flex;
		align-items: center;
		gap: 1rem;
		padding: 0.55rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.statut span {
		flex: 1;
	}
	.saisie {
		display: flex;
		gap: 0.5rem;
		align-items: center;
		margin-top: 0.75rem;
		flex-wrap: wrap;
	}
	.saisie input {
		flex: 1 1 10rem;
		width: auto;
	}
</style>
