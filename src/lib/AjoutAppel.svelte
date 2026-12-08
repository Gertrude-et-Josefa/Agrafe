<script>
	import { supabase } from '#lib/supabase.js';
	import { ref, projetsDuClient, creerProjet, creerClient } from '#lib/referentiel.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import NoteRapide from '#lib/NoteRapide.svelte';
	import ChampDuree from '#lib/ChampDuree.svelte';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Saisie rapide d'un appel terminé : on donne l'heure de début,
	 * la fin est l'heure du clic sur « Enregistrer ».
	 * @type {{ espaceId: string, fermer: (change: boolean) => void }}
	 */
	let { espaceId, fermer } = $props();

	const p = (n) => String(n).padStart(2, '0');
	const hhmm = (d) => `${p(d.getHours())}:${p(d.getMinutes())}`;
	// Fin : l'heure du clic sur « Ajouter un appel » ; début : 10 min avant. Tout reste modifiable.
	const clic = new Date();

	let jour = $state(`${clic.getFullYear()}-${p(clic.getMonth() + 1)}-${p(clic.getDate())}`);
	let debut = $state(hhmm(new Date(clic.getTime() - 10 * 60_000)));
	let fin = $state(hhmm(clic));
	let clientId = $state('');
	let projetId = $state('');
	let note = $state('');
	// L'étiquette « téléphone » (ou « appel ») est cochée d'office si elle existe
	// (y compris si la liste des étiquettes arrive après l'ouverture)
	let etiquettes = $state([]);
	let etiquettesTouchees = false;
	$effect(() => {
		const tel = ref.etiquettes.filter((e) => /t[ée]l[ée]phone|appel/i.test(e.nom)).map((e) => e.id);
		if (!etiquettesTouchees) etiquettes = tel;
	});
	let erreur = $state('');
	let occupe = $state(false);
	/** @type {HTMLInputElement | undefined} */
	let champNote = $state();

	let projets = $derived(clientId ? projetsDuClient(clientId) : []);

	// Le curseur est directement dans la note à l'ouverture
	$effect(() => {
		champNote?.focus();
	});

	/** @param {string} h */
	const aLHeure = (h) => new Date(`${jour}T${h}`);

	// Saisir une durée décale la fin (si on vient du début) ou le début (si on vient de la fin)
	/** @type {'debut' | 'fin'} */
	let ancre = $state('fin');
	/** @param {number} m */
	function appliquerDuree(m) {
		if (ancre === 'debut') fin = hhmm(new Date(aLHeure(debut).getTime() + m * 60_000));
		else debut = hhmm(new Date(aLHeure(fin).getTime() - m * 60_000));
	}

	/** @param {string} id */
	function basculer(id) {
		etiquettesTouchees = true;
		etiquettes = etiquettes.includes(id) ? etiquettes.filter((e) => e !== id) : [...etiquettes, id];
	}

	/** @param {SubmitEvent} e */
	async function enregistrer(e) {
		e.preventDefault();
		const d = aLHeure(debut);
		const f = aLHeure(fin);
		if (f <= d) {
			erreur = "L'heure de fin doit être après l'heure de début.";
			return;
		}
		occupe = true;
		erreur = '';
		try {
			const { data, error } = await supabase
				.from('temps')
				.insert({
					espace_id: espaceId,
					debut: d.toISOString(),
					fin: f.toISOString(),
					client_id: clientId || null,
					projet_id: projetId || null,
					note: note.trim() || null
				})
				.select('id')
				.single();
			if (error) throw error;
			if (etiquettes.length) {
				const { error: err } = await supabase
					.from('temps_etiquettes')
					.insert(etiquettes.map((etiquette_id) => ({ temps_id: data.id, etiquette_id, espace_id: espaceId })));
				if (err) throw err;
			}
			fermer(true);
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			occupe = false;
		}
	}
</script>

<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && fermer(false)}>
	<div class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-appel">
		<h2 id="titre-appel">Ajouter un appel</h2>
		<form onsubmit={enregistrer}>
			<div class="horaires">
				<div>
					<label for="a-jour">Jour</label>
					<input id="a-jour" type="date" bind:value={jour} required />
				</div>
				<div>
					<label for="a-debut">Début</label>
					<input id="a-debut" type="time" bind:value={debut} onfocus={() => (ancre = 'debut')} required />
				</div>
				<div>
					<label for="a-fin">Fin</label>
					<input id="a-fin" type="time" bind:value={fin} onfocus={() => (ancre = 'fin')} required />
				</div>
				<div>
					<label for="a-duree">Durée</label>
					<ChampDuree id="a-duree" debut={aLHeure(debut)} fin={aLHeure(fin)} onduree={appliquerDuree} />
				</div>
			</div>

			<label for="a-client">Client</label>
			<ChoixCreation
				id="a-client"
				bind:value={clientId}
				options={ref.clients.map((c) => ({ id: c.id, libelle: c.nom }))}
				vide="Aucun"
				nouveau="Nouveau client"
				oncreer={async (nom) => (await creerClient(nom)).id}
				onchoix={() => (projetId = '')}
			/>

			{#if clientId}
				<label for="a-projet">Projet</label>
				<ChoixCreation
					id="a-projet"
					bind:value={projetId}
					options={projets.map((pr) => ({ id: pr.id, libelle: '#' + pr.nom }))}
					nouveau="Nouveau projet"
					oncreer={async (nom) => (await creerProjet(clientId, nom)).id}
				/>
			{/if}

			<label for="a-note">Note</label>
			<NoteRapide
				id="a-note"
				bind:champ={champNote}
				bind:value={note}
				{clientId}
				{etiquettes}
				onclient={(id) => {
					if (id !== clientId) projetId = '';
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

			{#if ref.etiquettes.length}
				<div class="etiquettes" role="group" aria-label="Étiquettes">
					{#each ref.etiquettes as et (et.id)}
						<button type="button" class="etiquette" aria-pressed={etiquettes.includes(et.id)} onclick={() => basculer(et.id)}>
							{etiquettes.includes(et.id) ? '✓ ' : ''}{et.nom}
						</button>
					{/each}
				</div>
			{/if}

			{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

			<div class="actions">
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
		max-width: 520px;
		max-height: 90vh;
		overflow: auto;
	}
	h2 {
		margin: 0;
	}
	.horaires {
		display: grid;
		grid-template-columns: 1.3fr 1fr 1fr 0.8fr;
	}
	.horaires > div {
		min-width: 0;
	}
	.horaires input,
	.horaires :global(input) {
		min-width: 0;
		width: 100%;
		gap: 0.6rem;
		align-items: end;
	}
	.etiquettes {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		margin-top: 1rem;
	}
	.etiquette {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.75rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: #fff;
		cursor: pointer;
	}
	.etiquette[aria-pressed='true'] {
		background: var(--accent-clair);
		border-color: var(--accent);
		font-weight: 600;
	}
	.actions {
		display: flex;
		justify-content: flex-end;
		gap: 0.5rem;
		margin-top: 1.5rem;
	}
</style>
