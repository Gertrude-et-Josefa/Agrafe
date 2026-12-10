<script>
	import { supabase } from '#lib/supabase.js';
	import { ref, projetsDuClient, creerProjet, creerClient, clientsActifs, entreprisesDuClient, entrepriseParDefaut } from '#lib/referentiel.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import NoteRapide from '#lib/NoteRapide.svelte';
	import EtiquettesChoix from '#lib/EtiquettesChoix.svelte';
	import ChampDuree from '#lib/ChampDuree.svelte';
	import { versChampDate } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { taches, libelleTache } from '#lib/taches.svelte.js';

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
	let entrepriseId = $state(temps?.entreprise_id ?? '');
	let note = $state(temps?.note ?? '');
	let tacheId = $state(temps?.tache_id ?? '');
	// Tâches de l'entreprise (ou du client) pour y rattacher ce temps
	const tachesPossibles = $derived(
		!taches.disponible
			? []
			: taches.liste
					.filter((t) => (entrepriseId ? t.entreprise_id === entrepriseId : clientId && t.client_id === clientId) || t.id === tacheId)
					.sort((a, b) => (b.echeance ?? '').localeCompare(a.echeance ?? ''))
					.map((t) => ({ id: t.id, libelle: libelleTache(t), detail: t.echeance ? new Date(`${t.echeance}T00:00:00`).toLocaleDateString('fr-FR') : '' }))
	);
	let facturable = $state(temps?.facturable ?? true);
	let facture = $state(temps?.facture ?? false);
	let paye = $state(temps?.paye ?? false);
	let etiquettes = $state([...etiquettesDuTemps]);
	let erreur = $state('');
	let occupe = $state(false);
	let confirmerSuppression = $state(false);
	/** @type {HTMLInputElement | undefined} */
	let champNote = $state();

	// Nouveau temps : le curseur est directement dans la note
	$effect(() => {
		if (!temps) champNote?.focus();
	});

	// Saisir une durée décale la fin (si on vient du début) ou le début (si on vient de la fin)
	/** @type {'debut' | 'fin'} */
	let ancre = $state('fin');
	/** @param {number} sec */
	function appliquerDuree(sec) {
		if (ancre === 'debut') fin = versChampDate(new Date(new Date(debut).getTime() + sec * 1000));
		else debut = versChampDate(new Date(new Date(fin).getTime() - sec * 1000));
	}

	// Proposés : les actifs, plus la valeur déjà choisie si elle a été archivée depuis
	let projets = $derived(
		clientId ? [...projetsDuClient(clientId), ...ref.projets.filter((p) => p.id === projetId && p.archived_at)] : []
	);
	let entreprises = $derived(
		clientId ? [...entreprisesDuClient(clientId), ...ref.entreprises.filter((e) => e.id === entrepriseId && e.archived_at)] : []
	);
	let clients = $derived([...clientsActifs(), ...ref.clients.filter((c) => c.id === clientId && c.archived_at)]);

	$effect(() => {
		if (!facturable) {
			facture = false;
			paye = false;
		}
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
				...(ref.avecEntreprises ? { entreprise_id: entreprises.some((e) => e.id === entrepriseId) ? entrepriseId : null } : {}),
				note: note.trim() || null,
				...(taches.disponible ? { tache_id: tachesPossibles.some((t) => t.id === tacheId) ? tacheId : null } : {}),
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
			<div class="horaires">
				<div>
					<label for="t-debut">Début</label>
					<input id="t-debut" type="datetime-local" step="1" bind:value={debut} onfocus={() => (ancre = 'debut')} required />
				</div>
				<div>
					<label for="t-fin">Fin</label>
					<input id="t-fin" type="datetime-local" step="1" bind:value={fin} onfocus={() => (ancre = 'fin')} required />
				</div>
				<div>
					<label for="t-duree">Durée</label>
					<ChampDuree id="t-duree" debut={new Date(debut)} fin={new Date(fin)} onduree={appliquerDuree} />
				</div>
			</div>

			<div class="deux">
				<div>
					<label for="t-client">Client</label>
					<ChoixCreation
						id="t-client"
						bind:value={clientId}
						options={clients.map((c) => ({ id: c.id, libelle: c.nom, detail: entreprisesDuClient(c.id).map((e) => e.nom).join(', ') }))}
						vide="Aucun"
						nouveau="Nouveau client"
						oncreer={async (nom) => (await creerClient(nom)).id}
						onchoix={(id) => ((projetId = ''), (entrepriseId = entrepriseParDefaut(id) ?? ''))}
					/>
				</div>
				<div>
					<label for="t-projet">Projet</label>
					<ChoixCreation
						id="t-projet"
						bind:value={projetId}
						options={projets.map((p) => ({ id: p.id, libelle: '#' + p.nom }))}
						vide={clientId ? 'Aucun' : "Choisir d'abord un client"}
						disabled={!clientId}
						nouveau="Nouveau projet"
						oncreer={async (nom) => (await creerProjet(clientId, nom)).id}
					/>
				</div>
			</div>

			{#if entreprises.length > 1}
				<label for="t-entreprise">Entreprise</label>
				<select id="t-entreprise" bind:value={entrepriseId}>
					<option value="">Non précisée</option>
					{#each entreprises as en (en.id)}<option value={en.id}>{en.nom}</option>{/each}
				</select>
			{/if}

			{#if tachesPossibles.length}
				<label for="t-tache">Tâche</label>
				<ChoixCreation id="t-tache" bind:value={tacheId} vide="Aucune" options={tachesPossibles} />
			{/if}

			<label for="t-note">Description</label>
			<NoteRapide
				id="t-note"
				bind:champ={champNote}
				bind:value={note}
				{clientId}
				{etiquettes}
				onclient={(id, ent) => {
					if (id !== clientId) {
						projetId = '';
						entrepriseId = entrepriseParDefaut(id) ?? '';
					}
					if (ent) entrepriseId = ent;
					clientId = id;
				}}
				onprojet={(id) => {
					projetId = id;
				}}
				onnouveauprojet={async (nom) => {
					try {
						projetId = (await creerProjet(clientId, nom)).id;
					} catch (err) {
						erreur = messageErreur(err);
					}
				}}
				onnouveauclient={async (nom) => {
					try {
						clientId = (await creerClient(nom)).id;
						projetId = '';
					} catch (err) {
						erreur = messageErreur(err);
					}
				}}
				onetiquette={basculer}
			/>

			<p class="libelle">Étiquettes</p>
			<EtiquettesChoix selection={etiquettes} onbascule={basculer} />

			<fieldset>
				<legend>Facturation</legend>
				<label class="case"><input type="checkbox" bind:checked={facturable} /> Facturable</label>
				{#if facturable}<label class="case"><input type="checkbox" bind:checked={facture} /> Facturé</label>{/if}
				{#if facturable}<label class="case"><input type="checkbox" bind:checked={paye} /> Payé</label>{/if}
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
	.libelle {
		font-weight: 600;
		font-size: 0.9rem;
		margin: 1rem 0 -0.4rem;
	}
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
		flex-wrap: wrap;
		margin-top: 1.5rem;
	}
	.espace {
		flex: 1;
	}
	/* Sur téléphone, les boutons passent à la ligne au lieu de sortir de la fenêtre */
	@media (max-width: 560px) {
		.actions .espace {
			flex-basis: 100%;
			height: 0;
		}
		.actions .bouton {
			flex: 1;
		}
	}
	.danger {
		background: var(--erreur);
		border-color: var(--erreur);
	}
	.horaires {
		display: grid;
		grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
		gap: 0 1rem;
	}
	.horaires > div {
		min-width: 0;
	}
	.horaires > div:nth-child(3) {
		max-width: 8rem;
	}
	.horaires input,
	.horaires :global(input) {
		-webkit-appearance: none;
		appearance: none;
		min-width: 0;
		width: 100%;
	}
	@media (max-width: 560px) {
		.deux,
		.horaires {
			grid-template-columns: minmax(0, 1fr);
		}
	}
</style>
