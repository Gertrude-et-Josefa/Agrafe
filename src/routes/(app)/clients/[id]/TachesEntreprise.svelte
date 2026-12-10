<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { messageErreur } from '#lib/erreurs.js';
	import { versChampJour } from '#lib/duree.js';
	import LigneTache from '#lib/LigneTache.svelte';
	import LigneChose from '#lib/LigneChose.svelte';
	import PanneauChose from '#lib/PanneauChose.svelte';
	/** @type {string | null} */
	let choseOuverte = $state(null);
	import { supabase } from '#lib/supabase.js';
	import PanneauTache from '#lib/PanneauTache.svelte';
	import {
		taches,
		tachesDeLEntreprise,
		assignationsDe,
		ficheCatalogue,
		estFaite,
		rythme,
		assigner,
		desassigner,
		modifierTache,
		changerEcheance,
		chargerTaches
	} from '#lib/taches.svelte.js';

	/** @type {{ entreprise: any }} */
	let { entreprise } = $props();

	let erreur = $state('');
	// Choses à faire de l'entreprise : à faire d'abord, puis l'historique des faites
	/** @type {any[]} */
	let chosesChargees = $state([]);
	$effect(() => {
		const id = entreprise.id;
		supabase
			.from('choses_a_faire')
			.select('*')
			.eq('entreprise_id', id)
			.is('deleted_at', null)
			.then(({ data }) => (chosesChargees = data ?? []));
	});
	const chose = $derived(chosesChargees.find((c) => c.id === choseOuverte) ?? null);
	const choses = $derived(
		[...chosesChargees].sort((a, b) =>
			!a.fait_le !== !b.fait_le ? (a.fait_le ? 1 : -1) : a.fait_le ? b.fait_le.localeCompare(a.fait_le) : (a.echeance ?? '9').localeCompare(b.echeance ?? '9')
		)
	);

	let saisie = $state({ catalogue: '', premiere: '', fin: '', avecFin: false });

	/**
	 * Échéance proposée : la prochaine selon la règle de la tâche (jour du mois, JJ/MM),
	 * sinon la plus proche à venir parmi les tâches déjà créées ; sinon rien, à saisir.
	 * @param {string} catId
	 */
	function prochaineEcheance(catId) {
		const c = ficheCatalogue(catId);
		if (!c) return '';
		const auj = new Date();
		auj.setHours(0, 0, 0, 0);
		const jour = Number(c.jour_mois) || (c.mois_annee ? 1 : 0);
		/** @param {number} a @param {number} m */
		const dateDe = (a, m) => new Date(a, m, Math.min(jour, new Date(a, m + 1, 0).getDate()));
		if (jour && c.mois_annee) {
			let d = dateDe(auj.getFullYear(), Number(c.mois_annee) - 1);
			if (d < auj) d = dateDe(auj.getFullYear() + 1, Number(c.mois_annee) - 1);
			return versChampJour(d);
		}
		if (jour && c.frequence === 'mois') {
			let d = dateDe(auj.getFullYear(), auj.getMonth());
			if (d < auj) d = dateDe(auj.getFullYear(), auj.getMonth() + 1);
			return versChampJour(d);
		}
		const aujTexte = versChampJour(auj);
		const avenir = taches.liste.filter((t) => t.catalogue_id === catId && t.echeance && t.echeance >= aujTexte).map((t) => t.echeance).sort();
		return avenir[0] ?? '';
	}
	$effect(() => {
		const cat = saisie.catalogue;
		saisie.premiere = cat ? prochaineEcheance(cat) : '';
	});
	/** @type {string | null} assignation dont on modifie la fin */
	let finEditee = $state(null);
	let nouvelleFin = $state('');
	/** @param {any} a @param {string | null} fin */
	function changerFin(a, fin) {
		agir(async () => {
			await modifierTache('taches_assignees', a.id, { fin_le: fin || null });
			await chargerTaches(taches.espaceId);
			finEditee = null;
		});
	}
	const jourCourt = (/** @type {string} */ d) => new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR');
	/** @type {string | null} */
	let ouverte = $state(null);
	/** @type {Set<string>} assignations dont on montre toutes les occurrences */
	let deplies = $state(new Set());

	const toutes = $derived(tachesDeLEntreprise(entreprise.id));
	const tache = $derived(toutes.find((t) => t.id === ouverte) ?? null);
	const assignations = $derived(assignationsDe(entreprise.id));
	const catalogueActif = $derived(taches.catalogue.filter((c) => !c.archived_at));

	// À venir : pour une récurrence, seule la prochaine occurrence est montrée, les suivantes sont regroupées
	const ouvertes = $derived(toutes.filter((t) => !estFaite(t)).sort((a, b) => (a.echeance ?? '9').localeCompare(b.echeance ?? '9')));
	const visibles = $derived.by(() => {
		/** @type {Set<string>} */
		const vus = new Set();
		const auj = versChampJour(new Date());
		return ouvertes.filter((t) => {
			if (!t.assignation_id || deplies.has(t.assignation_id) || (t.echeance ?? '') <= auj) return true;
			if (vus.has(t.assignation_id)) return false;
			vus.add(t.assignation_id);
			return true;
		});
	});
	/** Occurrences masquées par assignation */
	const masquees = $derived.by(() => {
		/** @type {Map<string, number>} */
		const m = new Map();
		for (const t of ouvertes) if (t.assignation_id && !visibles.includes(t)) m.set(t.assignation_id, (m.get(t.assignation_id) ?? 0) + 1);
		return [...m.entries()];
	});
	const faites = $derived(toutes.filter(estFaite).sort((a, b) => (b.fait_le ?? '').localeCompare(a.fait_le ?? '')));

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	function ajouter() {
		if (!saisie.catalogue) return;
		agir(async () => {
			await assigner(saisie.catalogue, entreprise.id, saisie.premiere, saisie.avecFin && saisie.fin ? saisie.fin : null);
			saisie.catalogue = '';
			saisie.avecFin = false;
			saisie.fin = '';
		});
	}

	/** @param {any} a */
	async function retirer(a) {
		const nom = ficheCatalogue(a.catalogue_id)?.nom ?? '';
		if (!(await confirmer(`Retirer « ${nom} » ? Les échéances à venir sont annulées, les passées restent.`))) return;
		agir(() => desassigner(a.id));
	}

	/** @param {string} id */
	function deplier(id) {
		deplies = new Set([...deplies, id]);
	}
</script>

{#if !taches.disponible}
	<p class="message erreur">Tâches : la base n'est pas encore à jour (migration 11 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	<div class="disposition" class:avec-panneau={!!tache}>
		<div class="colonne">
			<form class="assigner" onsubmit={(e) => (e.preventDefault(), ajouter())}>
				<div>
					<label for="as-tache">Tâche</label>
					<ChoixCreation id="as-tache" bind:value={saisie.catalogue} vide="Aucune" options={catalogueActif.map((c) => ({ id: c.id, libelle: c.nom }))} />
				</div>
				<div>
					<label for="as-date">{ficheCatalogue(saisie.catalogue)?.recurrente ? 'Première échéance' : 'Échéance'}</label>
					<input id="as-date" type="date" bind:value={saisie.premiere} />
				</div>
				{#if ficheCatalogue(saisie.catalogue)?.recurrente}
					<div>
						<label for="as-fin-type">Fin</label>
						<select id="as-fin-type" bind:value={saisie.avecFin}>
							<option value={false}>Jamais</option>
							<option value={true}>À une date</option>
						</select>
					</div>
					{#if saisie.avecFin}
						<div>
							<label for="as-fin">Date de fin</label>
							<input id="as-fin" type="date" bind:value={saisie.fin} min={saisie.premiere} />
						</div>
					{/if}
				{/if}
				<button class="bouton" type="submit" disabled={!saisie.catalogue || !saisie.premiere}>Assigner</button>
			</form>
			{#if !catalogueActif.length}
				<p class="vide"><a href="/taches?onglet=catalogue">Créer des tâches dans le catalogue</a></p>
			{/if}

			{#if assignations.length}
				<section class="carte">
					<h2>Tâches assignées</h2>
					<ul class="liste">
						{#each assignations as a (a.id)}
							<li class="assignee">
								<span class="corps-assignee">
									<span><strong>{ficheCatalogue(a.catalogue_id)?.nom}</strong> <span class="doux">· {rythme(ficheCatalogue(a.catalogue_id))}</span></span>
									{#if !ficheCatalogue(a.catalogue_id)?.recurrente}
										{@const tp = taches.liste.find((x) => x.assignation_id === a.id && !estFaite(x))}
										{#if tp}
											{#if finEditee === a.id}
												<span class="fin">
													<label for="ech-{a.id}" class="visuellement-cache">Échéance</label>
													<input id="ech-{a.id}" type="date" bind:value={nouvelleFin} />
													<button class="bouton petit" disabled={!nouvelleFin} onclick={() => agir(async () => { await changerEcheance(tp, nouvelleFin); finEditee = null; })}>OK</button>
													<button class="lien" onclick={() => (finEditee = null)}>Annuler</button>
												</span>
											{:else}
												<button class="lien fin-lien" onclick={() => ((finEditee = a.id), (nouvelleFin = tp.echeance ?? ''))}>{tp.echeance ? `Échéance le ${jourCourt(tp.echeance)}` : 'Échéance'}</button>
											{/if}
										{/if}
									{:else}
										{#if finEditee === a.id}
											<span class="fin">
												<label for="fin-{a.id}" class="visuellement-cache">Date de fin</label>
												<input id="fin-{a.id}" type="date" bind:value={nouvelleFin} />
												<button class="bouton petit" disabled={!nouvelleFin} onclick={() => changerFin(a, nouvelleFin)}>OK</button>
												{#if a.fin_le}<button class="lien" onclick={() => changerFin(a, null)}>Jamais</button>{/if}
												<button class="lien" onclick={() => (finEditee = null)}>Annuler</button>
											</span>
										{:else}
											<button class="lien fin-lien" onclick={() => ((finEditee = a.id), (nouvelleFin = a.fin_le ?? ''))}>{a.fin_le ? `Fin le ${jourCourt(a.fin_le)}` : 'Fin : jamais'}</button>
										{/if}
									{/if}
								</span>
								<button class="icone" aria-label="Retirer {ficheCatalogue(a.catalogue_id)?.nom}" title="Retirer" onclick={() => retirer(a)}>
									<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
								</button>
							</li>
						{/each}
					</ul>
				</section>
			{/if}

			<section class="carte">
				<h2>En cours et à venir</h2>
				<ul class="liste">
					{#each visibles as t (t.id)}
						<LigneTache {t} avecEntreprise={false} onouvrir={(x) => (ouverte = x.id)} onerreur={(m) => (erreur = m)} />
					{:else}
						<li class="vide">Aucune tâche.</li>
					{/each}
				</ul>
				{#each masquees as [id, n] (id)}
					<button class="lien plus" onclick={() => deplier(id)}>+ {n} {taches.assignations.find((a) => a.id === id) ? ficheCatalogue(taches.assignations.find((a) => a.id === id)?.catalogue_id)?.nom : ''} à venir</button>
				{/each}
			</section>

			{#if faites.length}
				<section class="carte">
					<h2>Faites</h2>
					<ul class="liste">
						{#each faites as t (t.id)}
							<LigneTache {t} avecEntreprise={false} onouvrir={(x) => (ouverte = x.id)} onerreur={(m) => (erreur = m)} />
						{/each}
					</ul>
				</section>
			{/if}

			{#if choses.length}
				<section class="carte">
					<h2>Choses à faire</h2>
					<ul class="liste">
						{#each choses as c (c.id)}
							<LigneChose {c} avecClient={false} onouvrir={(x) => ((choseOuverte = x.id), (ouverte = null))} onerreur={(m) => (erreur = m)} />
						{/each}
					</ul>
				</section>
			{/if}
		</div>
		{#if tache}
			<div class="cote">
				<PanneauTache t={tache} onfermer={() => (ouverte = null)} />
			</div>
		{:else if chose}
			<div class="cote">
				<PanneauChose c={chose} onfermer={() => (choseOuverte = null)} />
			</div>
		{/if}
	</div>
{/if}

<style>
	.titre-fin {
		display: block;
		font-weight: 600;
		margin-bottom: 0.35rem;
	}
	.fin {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.5rem;
	}
	.fin input {
		width: auto;
	}
	.segments {
		display: inline-flex;
		background: var(--gris-bleute);
		border-radius: var(--rayon);
		padding: 0.25rem;
	}
	.segments button {
		font: inherit;
		padding: 0.45rem 0.8rem;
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
	.corps-assignee {
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: 0.3rem;
	}
	.fin-lien {
		font-size: 0.85rem;
	}
	.disposition {
		display: flex;
		flex-wrap: wrap;
		gap: 1rem;
		align-items: flex-start;
	}
	.colonne {
		flex: 999 1 420px;
		min-width: 0;
		display: flex;
		flex-direction: column;
		gap: 1rem;
	}
	.cote {
		flex: 1 1 340px;
		max-width: 440px;
		position: sticky;
		top: 1rem;
	}
	.assigner {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 180px), 1fr));
		gap: 0.6rem;
		align-items: end;
		padding: 0.9rem;
		border: 1px dashed var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
	}
	.assigner label {
		margin-top: 0;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	h2 {
		margin: 0 0 0.25rem;
		font-size: 1.05rem;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.assignee {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 0.5rem;
		padding: 0.4rem 0.25rem;
		border-bottom: 1px solid var(--bord);
	}
	.doux,
	.vide {
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.vide {
		padding: 0.5rem 0;
	}
	.icone {
		width: 2.1rem;
		height: 2.1rem;
		display: grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
	}
	.plus {
		margin-top: 0.6rem;
		font-size: 0.9rem;
	}
	@media (max-width: 800px) {
		.cote {
			position: static;
			max-width: none;
			order: -1;
		}
	}
</style>
