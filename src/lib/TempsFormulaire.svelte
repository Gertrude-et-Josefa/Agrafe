<script>
	import { supabase } from '#lib/supabase.js';
	import { ref, projetsDuClient } from '#lib/referentiel.svelte.js';
	import { versChampDate } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Saisie ou modification d'un temps.
	 * @type {{ espaceId: string, temps?: any, etiquettesDuTemps?: string[], fermer: (change: boolean) => void }}
	 */
	let { espaceId, temps = null, etiquettesDuTemps = [], fermer } = $props();

	const maintenant = new Date();
	const ilYaUneHeure = new Date(maintenant.getTime() - 3600_000);

	let debut = $state(versChampDate(temps?.debut ?? ilYaUneHeure));
	let fin = $state(temps?.fin ? versChampDate(temps.fin) : versChampDate(maintenant));
	let clientId = $state(temps?.client_id ?? '');
	let projetId = $state(temps?.projet_id ?? '');
	let note = $state(temps?.note ?? '');
	let facturable = $state(temps?.facturable ?? true);
	let facture = $state(temps?.facture ?? false);
	let paye = $state(temps?.paye ?? false);
	let etiquettes = $state([...etiquettesDuTemps]);
	let erreur = $state('');
	let occupe = $state(false);
	let confirmerSuppression = $state(false);

	let projets = $derived(clientId ? projetsDuClient(clientId) : []);

	$effect(() => {
		if (!facturable) facture = false;
		if (!facture) paye = false;
	});

	/** @param {string} id */
	function basculer(id) {
		etiquettes = etiquettes.includes(id) ? etiquettes.filter((e) => e !== id) : [...etiquettes, id];
	}

	/** @param {SubmitEvent} e */
	async function enregistrer(e) {
		e.preventDefault();
		erreur = '';
		const d = new Date(debut);
		const f = new Date(fin);
		if (f < d) {
			erreur = "L'heure de fin doit être après l'heure de début.";
			return;
		}
		occupe = true;
		try {
			const valeurs = {
				debut: d.toISOString(),
				fin: f.toISOString(),
				client_id: clientId || null,
				projet_id: projetId || null,
				note: note.trim() || null,
				facturable,
				facture,
				paye
			};
			let id = temps?.id;
			if (id) {
				const { error } = await supabase.from('temps').update(valeurs).eq('id', id);
				if (error) throw error;
			} else {
				const { data, error } = await supabase
					.from('temps')
					.insert({ ...valeurs, espace_id: espaceId })
					.select('id')
					.single();
				if (error) throw error;
				id = data.id;
			}
			// Étiquettes : on retire celles décochées, on ajoute les nouvelles
			const aRetirer = etiquettesDuTemps.filter((x) => !etiquettes.includes(x));
			const aAjouter = etiquettes.filter((x) => !etiquettesDuTemps.includes(x));
			if (aRetirer.length) {
				const { error } = await supabase.from('temps_etiquettes').delete().eq('temps_id', id).in('etiquette_id', aRetirer);
				if (error) throw error;
			}
			if (aAjouter.length) {
				const { error } = await supabase
					.from('temps_etiquettes')
					.insert(aAjouter.map((etiquette_id) => ({ temps_id: id, etiquette_id, espace_id: espaceId })));
				if (error) throw error;
			}
			fermer(true);
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			occupe = false;
		}
	}

	async function supprimer() {
		occupe = true;
		const { error } = await supabase.from('temps').update({ deleted_at: new Date().toISOString() }).eq('id', temps.id);
		occupe = false;
		if (error) erreur = messageErreur(error);
		else fermer(true);
	}
</script>

<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && fermer(false)}>
	<div class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-temps">
		<h2 id="titre-temps">{temps ? 'Modifier le temps' : 'Ajouter un temps'}</h2>
		<form onsubmit={enregistrer}>
			<div class="deux">
				<div>
					<label for="t-debut">Début</label>
					<input id="t-debut" type="datetime-local" bind:value={debut} required />
				</div>
				<div>
					<label for="t-fin">Fin</label>
					<input id="t-fin" type="datetime-local" bind:value={fin} required />
				</div>
			</div>

			<div class="deux">
				<div>
					<label for="t-client">Client</label>
					<select id="t-client" bind:value={clientId} onchange={() => (projetId = '')}>
						<option value="">Aucun</option>
						{#each ref.clients as c (c.id)}<option value={c.id}>{c.nom}</option>{/each}
					</select>
				</div>
				<div>
					<label for="t-projet">Projet</label>
					<select id="t-projet" bind:value={projetId} disabled={!clientId}>
						<option value="">Aucun</option>
						{#each projets as p (p.id)}<option value={p.id}>#{p.nom}</option>{/each}
					</select>
				</div>
			</div>

			<label for="t-note">Note</label>
			<input id="t-note" bind:value={note} />

			{#if ref.etiquettes.length}
				<fieldset>
					<legend>Étiquettes</legend>
					{#each ref.etiquettes as et (et.id)}
						<label class="case"><input type="checkbox" checked={etiquettes.includes(et.id)} onchange={() => basculer(et.id)} /> {et.nom}</label>
					{/each}
				</fieldset>
			{/if}

			<fieldset>
				<legend>Facturation</legend>
				<label class="case"><input type="checkbox" bind:checked={facturable} /> Facturable</label>
				{#if facturable}<label class="case"><input type="checkbox" bind:checked={facture} /> Facturé</label>{/if}
				{#if facture}<label class="case"><input type="checkbox" bind:checked={paye} /> Payé</label>{/if}
			</fieldset>

			{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

			<div class="actions">
				{#if temps}
					{#if confirmerSuppression}
						<button type="button" class="bouton danger" onclick={supprimer} disabled={occupe}>Confirmer la suppression</button>
					{:else}
						<button type="button" class="lien" onclick={() => (confirmerSuppression = true)}>Supprimer</button>
					{/if}
				{/if}
				<span class="espace"></span>
				<button type="button" class="bouton secondaire" onclick={() => fermer(false)}>Annuler</button>
				<button type="submit" class="bouton" disabled={occupe}>Enregistrer</button>
			</div>
		</form>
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
		max-width: 560px;
		max-height: 90vh;
		overflow: auto;
	}
	h2 {
		margin: 0;
	}
	.deux {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 0 1rem;
	}
	fieldset {
		border: 0;
		padding: 0;
		margin: 1rem 0 0;
		display: flex;
		flex-wrap: wrap;
		gap: 0.25rem 1.25rem;
	}
	legend {
		font-weight: 600;
		font-size: 0.9rem;
		margin-bottom: 0.35rem;
		width: 100%;
	}
	.case {
		display: flex;
		align-items: center;
		gap: 0.4rem;
		font-weight: 400;
		margin: 0;
	}
	.case input {
		width: auto;
	}
	.actions {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		margin-top: 1.5rem;
	}
	.espace {
		flex: 1;
	}
	.danger {
		background: var(--erreur);
		border-color: var(--erreur);
	}
	@media (max-width: 480px) {
		.deux {
			grid-template-columns: 1fr;
		}
	}
</style>
