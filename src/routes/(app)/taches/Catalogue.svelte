<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { lireDuree, ecrireDuree } from '#lib/duree.js';
	import { nomEntreprise, nomClient } from '#lib/referentiel.svelte.js';
	import { taches, rythme, creerCatalogue, modifierTache, assigner, chargerTaches } from '#lib/taches.svelte.js';
	import { ref as referentiel, clientsActifs } from '#lib/referentiel.svelte.js';
	import { versChampJour } from '#lib/duree.js';

	/** @type {{ nouveau?: number }} compteur : augmente quand on clique sur « + Nouvelle tâche » */
	let { nouveau = 0 } = $props();
	let dernierNouveau = 0;
	$effect(() => {
		if (nouveau > dernierNouveau) {
			dernierNouveau = nouveau;
			ouvrir(null);
		}
	});

	// Assignation depuis le catalogue
	let assignation = $state(/** @type {{ entreprise: string, premiere: string } | null} */ (null));
	const entreprisesAssignables = $derived.by(() => {
		const actifs = new Set(clientsActifs().map((c) => c.id));
		const deja = new Set(edition?.id ? taches.assignations.filter((a) => a.catalogue_id === edition.id).map((a) => a.entreprise_id) : []);
		return referentiel.entreprises
			.filter((e) => !e.archived_at && actifs.has(e.client_id) && !deja.has(e.id))
			.map((e) => ({ id: e.id, libelle: e.nom === nomClient(e.client_id) ? e.nom : `${nomClient(e.client_id)} · ${e.nom}` }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'));
	});
	async function assignerIci() {
		if (!assignation?.entreprise || !edition?.id) return;
		try {
			await assigner(edition.id, assignation.entreprise, assignation.premiere);
			assignation = null;
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	/** Copie d'une tâche du catalogue */
	async function dupliquer() {
		if (!edition?.id) return;
		const { id, created_at, updated_at, deleted_at, archived_at, espace_id, duree, ...reste } = edition;
		try {
			const c = await creerCatalogue({ ...reste, nom: `${edition.nom} (copie)` });
			ouvrir(c);
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	let erreur = $state('');
	/** @type {string | null} */
	let choisie = $state(null);
	/** @type {any | null} copie en cours d'édition */
	let edition = $state(null);

	const liste = $derived(taches.catalogue.filter((c) => !c.archived_at));
	const assignees = $derived(edition?.id ? taches.assignations.filter((a) => a.catalogue_id === edition.id) : []);

	/** @param {any | null} c */
	function ouvrir(c) {
		erreur = '';
		choisie = c?.id ?? null;
		edition = c
			? { ...c, jour_mois: c.jour_mois ?? '', duree: c.duree_forfait_min ? ecrireDuree(c.duree_forfait_min) : '' }
			: {
					nom: '',
					recurrente: false,
					frequence: 'mois',
					intervalle: 1,
					jour_mois: '',
					fin_type: 'jamais',
					fin_date: '',
					fin_nombre: '',
					periode: 'aucune',
					anticipation_jours: 7,
					comptage: 'reel',
					duree: '',
					justificatif_obligatoire: false,
					commandable: false
				};
	}

	async function enregistrer() {
		const e = edition;
		if (!e?.nom?.trim()) {
			erreur = 'Le nom est obligatoire.';
			return;
		}
		const minutes = e.comptage === 'forfait' ? lireDuree(String(e.duree ?? '')) : null;
		if (e.comptage === 'forfait' && !minutes) {
			erreur = 'Indiquez la durée du forfait (ex. 0:30).';
			return;
		}
		const valeurs = {
			nom: e.nom.trim(),
			recurrente: e.recurrente,
			frequence: e.frequence,
			intervalle: Math.max(1, Number(e.intervalle) || 1),
			jour_mois: e.recurrente && (e.frequence === 'mois' || e.frequence === 'annee') && Number(e.jour_mois) >= 1 ? Math.min(31, Number(e.jour_mois)) : null,
			fin_type: e.recurrente ? e.fin_type : 'jamais',
			fin_date: e.recurrente && e.fin_type === 'date' && e.fin_date ? e.fin_date : null,
			fin_nombre: e.recurrente && e.fin_type === 'nombre' && e.fin_nombre ? Number(e.fin_nombre) : null,
			periode: e.recurrente ? e.periode : 'aucune',
			anticipation_jours: Math.max(0, Number(e.anticipation_jours) || 0),
			comptage: e.comptage,
			duree_forfait_min: minutes,
			justificatif_obligatoire: e.justificatif_obligatoire,
			commandable: e.commandable
		};
		erreur = '';
		try {
			if (e.id) {
				await modifierTache('taches_catalogue', e.id, valeurs);
				// la base a pu replanifier les occurrences à venir
				await chargerTaches(taches.espaceId);
			}
			else {
				const c = await creerCatalogue(valeurs);
				choisie = c.id;
				edition = { ...c, duree: e.duree };
			}
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	async function archiver() {
		if (!edition?.id || !confirm(`Archiver « ${edition.nom} » ? Elle n'est plus proposée ; les tâches déjà créées restent.`)) return;
		try {
			await modifierTache('taches_catalogue', edition.id, { archived_at: new Date().toISOString() });
			edition = null;
			choisie = null;
		} catch (err) {
			erreur = messageErreur(err);
		}
	}
</script>

<div class="disposition">
	<div class="liste-col">
		<ul class="liste">
			{#each liste as c (c.id)}
				<li>
					<button class:actif={c.id === choisie} onclick={() => ouvrir(c)}>
						<strong>{c.nom}</strong>
						<span>{c.recurrente ? 'Récurrente' : 'Ponctuelle'} · {c.comptage === 'forfait' ? `forfait ${ecrireDuree(c.duree_forfait_min ?? 0)}` : 'temps réel'}</span>
					</button>
				</li>
			{:else}
				<li class="vide">Aucune tâche.</li>
			{/each}
		</ul>
	</div>

	{#if edition}
		<section class="carte">
			<form onsubmit={(ev) => (ev.preventDefault(), enregistrer())}>
				<label for="ca-nom">Nom</label>
				<input id="ca-nom" bind:value={edition.nom} />

				<span class="titre">Type</span>
				<div class="segments" role="radiogroup" aria-label="Type">
					<button type="button" role="radio" aria-checked={!edition.recurrente} onclick={() => (edition.recurrente = false)}>Ponctuelle</button>
					<button type="button" role="radio" aria-checked={edition.recurrente} onclick={() => (edition.recurrente = true)}>Récurrente</button>
				</div>

				{#if edition.recurrente}
					<div class="ligne">
						<span>Tous les</span>
						<label for="ca-int" class="visuellement-cache">Intervalle</label>
						<input id="ca-int" class="court" type="number" min="1" max="60" bind:value={edition.intervalle} />
						<label for="ca-freq" class="visuellement-cache">Fréquence</label>
						<select id="ca-freq" class="auto" bind:value={edition.frequence}>
							<option value="jour">jours</option>
							<option value="semaine">semaines</option>
							<option value="mois">mois</option>
							<option value="annee">ans</option>
						</select>
						{#if edition.frequence === 'mois' || edition.frequence === 'annee'}
							<span>le</span>
							<label for="ca-jour" class="visuellement-cache">Jour du mois</label>
							<input id="ca-jour" class="court" type="number" min="1" max="31" bind:value={edition.jour_mois} />
						{/if}
						<span>fin</span>
						<label for="ca-fin" class="visuellement-cache">Fin</label>
						<select id="ca-fin" class="auto" bind:value={edition.fin_type}>
							<option value="jamais">jamais</option>
							<option value="date">à une date</option>
							<option value="nombre">après un nombre de fois</option>
						</select>
						{#if edition.fin_type === 'date'}
							<label for="ca-fin-date" class="visuellement-cache">Date de fin</label>
							<input id="ca-fin-date" class="auto" type="date" bind:value={edition.fin_date} />
						{:else if edition.fin_type === 'nombre'}
							<label for="ca-fin-n" class="visuellement-cache">Nombre de fois</label>
							<input id="ca-fin-n" class="court" type="number" min="1" bind:value={edition.fin_nombre} />
						{/if}
					</div>
					<div class="ligne">
						<span>Nom affiché avec</span>
						<label for="ca-per" class="visuellement-cache">Période dans le nom</label>
						<select id="ca-per" class="auto" bind:value={edition.periode}>
							<option value="aucune">rien</option>
							<option value="echeance">le mois de l'échéance</option>
							<option value="precedente">le mois précédent</option>
						</select>
					</div>
					<div class="ligne">
						<span>Afficher sur l'Accueil</span>
						<label for="ca-ant" class="visuellement-cache">Jours avant l'échéance</label>
						<input id="ca-ant" class="court" type="number" min="0" max="365" bind:value={edition.anticipation_jours} />
						<span>jours avant l'échéance</span>
					</div>
				{/if}

				<span class="titre">Temps</span>
				<div class="ligne">
					<div class="segments" role="radiogroup" aria-label="Temps">
						<button type="button" role="radio" aria-checked={edition.comptage === 'reel'} onclick={() => (edition.comptage = 'reel')}>Temps réel</button>
						<button type="button" role="radio" aria-checked={edition.comptage === 'forfait'} onclick={() => (edition.comptage = 'forfait')}>Forfait</button>
					</div>
					{#if edition.comptage === 'forfait'}
						<label for="ca-duree" class="visuellement-cache">Durée du forfait</label>
						<input id="ca-duree" class="court large" bind:value={edition.duree} placeholder="0:30" inputmode="numeric" />
					{/if}
				</div>

				<label class="case"><input type="checkbox" bind:checked={edition.justificatif_obligatoire} /> Justificatif obligatoire</label>
				<label class="case"><input type="checkbox" bind:checked={edition.commandable} /> Commandable par le client</label>

				{#if edition.id}
					<span class="titre">Clients</span>
					<div class="pastilles">
						{#each assignees as a (a.id)}
							<a class="pastille" href="/clients/{a.client_id}?onglet={a.entreprise_id}&sous=taches">{nomEntreprise(a.entreprise_id) || nomClient(a.client_id)}</a>
						{/each}
						{#if !assignation}
							<button type="button" class="pastille ajout" onclick={() => (assignation = { entreprise: '', premiere: versChampJour(new Date()) })}>+ Assigner</button>
						{/if}
					</div>
					{#if assignation}
						<div class="ligne">
							<label for="ca-ent" class="visuellement-cache">Entreprise</label>
							<select id="ca-ent" class="auto" bind:value={assignation.entreprise}>
								<option value="" disabled></option>
								{#each entreprisesAssignables as e (e.id)}<option value={e.id}>{e.libelle}</option>{/each}
							</select>
							<label for="ca-prem" class="visuellement-cache">Première échéance</label>
							<input id="ca-prem" class="auto" type="date" bind:value={assignation.premiere} />
							<button type="button" class="bouton secondaire" disabled={!assignation.entreprise} onclick={assignerIci}>Assigner</button>
							<button type="button" class="lien" onclick={() => (assignation = null)}>Annuler</button>
						</div>
					{/if}
				{/if}

				{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
				<div class="actions">
					{#if edition.id}
						<button type="button" class="lien" onclick={dupliquer}>Dupliquer</button>
						<button type="button" class="lien" onclick={archiver}>Archiver</button>
					{/if}
					<span class="espace"></span>
					<button type="submit" class="bouton">Enregistrer</button>
				</div>
				{#if edition.id}<p class="doux">{rythme(edition)}</p>{/if}
			</form>
		</section>
	{/if}
</div>

<style>
	.disposition {
		display: flex;
		flex-wrap: wrap;
		gap: 1.25rem;
		align-items: flex-start;
	}
	.liste-col {
		flex: 1 1 240px;
		max-width: 300px;
		display: flex;
		flex-direction: column;
		gap: 0.75rem;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.liste button {
		width: 100%;
		display: flex;
		flex-direction: column;
		text-align: left;
		font: inherit;
		padding: 0.7rem 0.9rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.liste button.actif {
		border-color: var(--corail);
	}
	.liste span,
	.vide,
	.doux {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.carte {
		flex: 999 1 460px;
		min-width: 0;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
	}
	.carte form > label:first-child {
		margin-top: 0;
	}
	.titre {
		display: block;
		font-weight: 600;
		font-size: 0.9rem;
		margin: 1rem 0 0.35rem;
	}
	.segments {
		display: inline-flex;
		background: var(--gris-bleute);
		border-radius: var(--rayon);
		padding: 0.25rem;
	}
	.segments button {
		font: inherit;
		padding: 0.45rem 0.9rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.segments button[aria-checked='true'] {
		background: var(--carte);
		color: var(--petrole);
		font-weight: 600;
	}
	.ligne {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.5rem;
		margin-top: 0.75rem;
	}
	.court {
		width: 4.5rem;
	}
	.court.large {
		width: 6rem;
	}
	.auto {
		width: auto;
	}
	.case {
		display: flex;
		align-items: center;
		gap: 0.6rem;
		font-weight: 400;
		margin: 0.9rem 0 0;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
	}
	.pastille.ajout {
		font: inherit;
		background: var(--carte);
		border: 1px dashed var(--bord);
		cursor: pointer;
	}
	.pastille {
		padding: 0.3rem 0.75rem;
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
		text-decoration: none;
	}
	.actions {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		margin-top: 1.25rem;
	}
	.espace {
		flex: 1;
	}
</style>
