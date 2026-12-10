<script>
	import { goto } from '$app/navigation';
	import { messageErreur } from '#lib/erreurs.js';
	import { nomEntreprise, ref } from '#lib/referentiel.svelte.js';
	import { taches, ficheCatalogue, rythme, estFaite, libelleTache, arreterPrestation } from '#lib/taches.svelte.js';

	/** @type {{ client: any, onfermer: () => void }} */
	let { client, onfermer } = $props();

	let erreur = $state('');
	let occupe = $state(false);

	// Une ligne par tâche assignée (récurrence) et par tâche ouverte hors assignation
	const lignes = $state(
		[
			...taches.assignations
				.filter((a) => a.client_id === client.id)
				.map((a) => {
					const aVenir = taches.liste.filter((t) => t.assignation_id === a.id && !estFaite(t)).length;
					const c = ficheCatalogue(a.catalogue_id);
					return { id: a.id, nom: c?.nom ?? '', info: [nomEntreprise(a.entreprise_id), c?.recurrente ? `${rythme(c)}, ${aVenir} à venir` : 'à la demande'].filter(Boolean).join(' · '), action: 'annuler' };
				}),
			...taches.liste
				.filter((t) => t.client_id === client.id && !t.assignation_id && !estFaite(t))
				.map((t) => ({ id: t.id, nom: libelleTache(t), info: nomEntreprise(t.entreprise_id), action: 'annuler' }))
		]
	);
	let tous = $state('annuler');

	function valider() {
		occupe = true;
		erreur = '';
		arreterPrestation(client.id, lignes.filter((l) => l.action === 'garder').map((l) => l.id))
			.then(() => {
				const c = ref.clients.find((x) => x.id === client.id);
				if (c) c.archived_at = new Date().toISOString();
				onfermer();
				goto('/clients');
			})
			.catch((e) => (erreur = messageErreur(e)))
			.finally(() => (occupe = false));
	}
</script>

<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && onfermer()}>
	<div class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-arret">
		<h2 id="titre-arret">Arrêter la prestation de {client.nom}</h2>
		{#if lignes.length}
			<div class="tous">
				<span>Pour toutes les tâches</span>
				<label for="ar-tous" class="visuellement-cache">Action pour toutes</label>
				<select id="ar-tous" bind:value={tous}>
					<option value="annuler">Annuler</option>
					<option value="garder">Garder</option>
				</select>
				<button type="button" class="bouton secondaire" onclick={() => lignes.forEach((l) => (l.action = tous))}>Appliquer à toutes</button>
			</div>
			<div class="defile">
				<table>
					<thead><tr><th scope="col">Tâche</th><th scope="col">Action</th></tr></thead>
					<tbody>
						{#each lignes as l, i (l.id)}
							<tr>
								<th scope="row"><strong>{l.nom}</strong>{#if l.info}<div class="info">{l.info}</div>{/if}</th>
								<td>
									<label for="ar-{i}" class="visuellement-cache">Action pour {l.nom}</label>
									<select id="ar-{i}" bind:value={l.action}>
										<option value="annuler">Annuler</option>
										<option value="garder">Garder</option>
									</select>
								</td>
							</tr>
						{/each}
					</tbody>
				</table>
			</div>
		{/if}
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		<div class="actions">
			<span class="espace"></span>
			<button type="button" class="bouton secondaire" onclick={onfermer}>Retour</button>
			<button type="button" class="bouton arreter" disabled={occupe || !taches.disponible} onclick={valider}>Arrêter la prestation</button>
		</div>
	</div>
</div>

<style>
	.fond {
		position: fixed;
		inset: 0;
		background: rgb(0 0 0 / 0.4);
		display: grid;
		place-items: center;
		padding: 1rem;
		z-index: 20;
	}
	.fenetre {
		background: var(--carte);
		border-radius: var(--rayon);
		padding: 1.5rem;
		width: 100%;
		max-width: 620px;
		max-height: 90vh;
		overflow: auto;
		display: flex;
		flex-direction: column;
		gap: 1rem;
	}
	h2 {
		margin: 0;
	}
	.tous {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
		padding: 0.75rem;
		background: var(--fond);
		border-radius: var(--rayon);
	}
	.tous span {
		flex-basis: 100%;
		font-weight: 600;
	}
	.tous select {
		width: auto;
		flex: 1 1 8rem;
	}
	.defile {
		position: relative;
		overflow-x: auto;
	}
	table {
		width: 100%;
		border-collapse: collapse;
	}
	th,
	td {
		text-align: left;
		padding: 0.55rem 0.5rem;
		border-bottom: 1px solid var(--bord);
		font-weight: 400;
	}
	thead th {
		font-size: 0.8rem;
		color: var(--texte-doux);
		font-weight: 600;
	}
	td select {
		width: 9rem;
	}
	.info {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
	.espace {
		flex: 1;
	}
	.arreter {
		background: var(--corail);
		border-color: var(--corail);
	}
</style>
