<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { secondes, hm, versChampJour } from '#lib/duree.js';
	import { ref, nomClient, nomEntreprise, clientsActifs } from '#lib/referentiel.svelte.js';
	import LigneTache from '#lib/LigneTache.svelte';
	import PanneauTache from '#lib/PanneauTache.svelte';
	import { taches, tachesAccueil, creerTache, creerChose, modifierTache, libelleTache } from '#lib/taches.svelte.js';

	const MOIS = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];

	let erreur = $state('');
	/** @type {string | null} */
	let ouverte = $state(null);
	const tache = $derived(taches.liste.find((t) => t.id === ouverte) ?? null);

	// Entreprises proposées : celles des clients actifs
	const entreprises = $derived.by(() => {
		const actifs = new Set(clientsActifs().map((c) => c.id));
		return ref.entreprises
			.filter((e) => !e.archived_at && actifs.has(e.client_id))
			.map((e) => ({ ...e, libelle: e.nom === nomClient(e.client_id) ? e.nom : `${nomClient(e.client_id)} · ${e.nom}` }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'));
	});
	const clientDe = (/** @type {string} */ id) => ref.entreprises.find((e) => e.id === id)?.client_id ?? null;

	// ------------------------------------------------------------ tâches
	let formTache = $state(false);
	let nt = $state({ catalogue: '', entreprise: '', echeance: '' });
	const catalogue = $derived(taches.catalogue.filter((c) => !c.archived_at));
	const liste = $derived(tachesAccueil());

	async function ajouterTache() {
		const c = catalogue.find((x) => x.id === nt.catalogue);
		if (!c || !nt.entreprise) return;
		await agir(async () => {
			await creerTache({ espace_id: taches.espaceId, catalogue_id: c.id, nom: c.nom, entreprise_id: nt.entreprise, client_id: clientDe(nt.entreprise), echeance: nt.echeance || null });
			nt = { catalogue: '', entreprise: '', echeance: '' };
			formTache = false;
		});
	}

	// ------------------------------------------------------------ choses à faire
	let formChose = $state(false);
	let nc = $state({ titre: '', entreprise: '', echeance: '' });
	const choses = $derived(taches.choses.filter((c) => !c.fait_le).sort((a, b) => (a.echeance ?? '9').localeCompare(b.echeance ?? '9')));

	async function ajouterChose() {
		if (!nc.titre.trim()) return;
		await agir(async () => {
			await creerChose({ espace_id: taches.espaceId, titre: nc.titre.trim(), entreprise_id: nc.entreprise || null, client_id: nc.entreprise ? clientDe(nc.entreprise) : null, echeance: nc.echeance || null });
			nc = { titre: '', entreprise: '', echeance: '' };
			formChose = false;
		});
	}

	/** @param {any} c */
	const faite = (c) => agir(() => modifierTache('choses_a_faire', c.id, { fait_le: new Date().toISOString() }));

	/** @param {string | null} d */
	const jourCourt = (d) => (d ? new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) : '');
	const auj = versChampJour(new Date());

	// ------------------------------------------------------------ finalisation et facturation
	/** @type {any[]} */
	let aFacturer = $state([]);
	$effect(() => {
		const espace = taches.espaceId;
		if (!espace) return;
		supabase
			.from('temps')
			.select('debut, fin, client_id, entreprise_id')
			.eq('espace_id', espace)
			.is('deleted_at', null)
			.not('fin', 'is', null)
			.eq('facturable', true)
			.eq('facture', false)
			.then(({ data, error }) => {
				if (error) erreur = messageErreur(error);
				else aFacturer = data ?? [];
			});
	});

	const finalisation = $derived.by(() => {
		/** @type {Map<string, { cle: string, client: string | null, entreprise: string | null, annee: number, mois: number, minutes: number, provisoires: any[] }>} */
		const lignes = new Map();
		/** @param {string | null} client @param {string | null} entreprise @param {Date} d */
		const ligne = (client, entreprise, d) => {
			const cle = `${entreprise ?? client ?? ''}|${d.getFullYear()}-${d.getMonth()}`;
			if (!lignes.has(cle)) lignes.set(cle, { cle, client, entreprise, annee: d.getFullYear(), mois: d.getMonth(), minutes: 0, provisoires: [] });
			return /** @type {any} */ (lignes.get(cle));
		};
		for (const t of aFacturer) ligne(t.client_id, t.entreprise_id, new Date(t.debut)).minutes += secondes(t.debut, t.fin) / 60;
		for (const t of taches.liste.filter((x) => x.provisoire))
			ligne(t.client_id ?? clientDe(t.entreprise_id), t.entreprise_id, new Date(t.fait_le ?? `${t.echeance}T00:00:00`)).provisoires.push(t);
		return [...lignes.values()].sort((a, b) => a.annee - b.annee || a.mois - b.mois || nomLigne(a).localeCompare(nomLigne(b), 'fr'));
	});
	/** @param {any} l */
	const nomLigne = (l) => (l.entreprise ? nomEntreprise(l.entreprise) : nomClient(l.client)) || 'Sans client';
	/** @param {any} l */
	const lienRapport = (l) => {
		const du = versChampJour(new Date(l.annee, l.mois, 1));
		const au = versChampJour(new Date(l.annee, l.mois + 1, 0));
		return `/temps/rapport?client=${l.client ?? ''}&du=${du}&au=${au}`;
	};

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

<h1>Accueil</h1>

{#if !taches.pret}
	<p class="doux">Chargement…</p>
{:else if !taches.disponible}
	<p class="message erreur">Tâches : la base n'est pas encore à jour (migration 11 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	<div class="disposition">
		<div class="colonne">
			<section class="carte">
				<div class="entete">
					<h2>Tâches</h2>
					<button class="plus" aria-label="Ajouter une tâche" aria-expanded={formTache} onclick={() => (formTache = !formTache)}>+</button>
				</div>
				{#if formTache}
					<form class="ajout" onsubmit={(e) => (e.preventDefault(), ajouterTache())}>
						<label for="nt-cat" class="visuellement-cache">Tâche</label>
						<select id="nt-cat" bind:value={nt.catalogue}>
							<option value="" disabled>Tâche</option>
							{#each catalogue as c (c.id)}<option value={c.id}>{c.nom}</option>{/each}
						</select>
						<label for="nt-ent" class="visuellement-cache">Entreprise</label>
						<select id="nt-ent" bind:value={nt.entreprise}>
							<option value="" disabled>Entreprise</option>
							{#each entreprises as e (e.id)}<option value={e.id}>{e.libelle}</option>{/each}
						</select>
						<label for="nt-ech" class="visuellement-cache">Échéance</label>
						<input id="nt-ech" type="date" bind:value={nt.echeance} />
						<button class="bouton" type="submit" disabled={!nt.catalogue || !nt.entreprise}>Ajouter</button>
					</form>
				{/if}
				<ul class="liste">
					{#each liste as t (t.id)}
						<LigneTache {t} onouvrir={(x) => (ouverte = x.id)} onerreur={(m) => (erreur = m)} />
					{:else}
						<li class="vide">Aucune tâche.</li>
					{/each}
				</ul>
			</section>

			<section class="carte">
				<div class="entete">
					<h2>Choses à faire</h2>
					<button class="plus" aria-label="Ajouter une chose à faire" aria-expanded={formChose} onclick={() => (formChose = !formChose)}>+</button>
				</div>
				{#if formChose}
					<form class="ajout" onsubmit={(e) => (e.preventDefault(), ajouterChose())}>
						<label for="nc-titre" class="visuellement-cache">Chose à faire</label>
						<input id="nc-titre" class="large" bind:value={nc.titre} placeholder="Chose à faire" />
						<label for="nc-ent" class="visuellement-cache">Entreprise</label>
						<select id="nc-ent" bind:value={nc.entreprise}>
							<option value="">Sans client</option>
							{#each entreprises as e (e.id)}<option value={e.id}>{e.libelle}</option>{/each}
						</select>
						<label for="nc-ech" class="visuellement-cache">Échéance</label>
						<input id="nc-ech" type="date" bind:value={nc.echeance} />
						<button class="bouton" type="submit" disabled={!nc.titre.trim()}>Ajouter</button>
					</form>
				{/if}
				<ul class="liste">
					{#each choses as c (c.id)}
						<li class="chose">
							<input type="checkbox" aria-label="Fait : {c.titre}" onchange={() => faite(c)} />
							<span class="corps">
								<strong>{c.titre}</strong>
								<span class="sous">{[c.entreprise_id ? nomEntreprise(c.entreprise_id) : c.client_id ? nomClient(c.client_id) : '', jourCourt(c.echeance)].filter(Boolean).join(' · ')}</span>
							</span>
							{#if c.echeance && c.echeance < auj}<span class="badge retard">En retard</span>{/if}
						</li>
					{:else}
						<li class="vide">Rien à faire.</li>
					{/each}
				</ul>
			</section>

			<section class="carte">
				<h2>Finalisation et facturation</h2>
				<div class="defile">
					<table>
						<thead>
							<tr><th>Entreprise</th><th>Mois</th><th class="nombre">Heures</th><th>Statuts</th></tr>
						</thead>
						<tbody>
							{#each finalisation as l (l.cle)}
								<tr>
									<td><a href={lienRapport(l)}>{nomLigne(l)}</a></td>
									<td>{MOIS[l.mois]} {l.annee}</td>
									<td class="nombre">{l.minutes ? hm(l.minutes) : ''}</td>
									<td>
										<div class="statuts">
											{#if l.minutes}<span class="badge a-facturer">À facturer</span>{/if}
											{#each l.provisoires as t (t.id)}
												<button class="badge provisoire" onclick={() => (ouverte = t.id)}>{libelleTache(t)} : justificatif</button>
											{/each}
										</div>
									</td>
								</tr>
							{:else}
								<tr><td colspan="4" class="vide">Rien à facturer.</td></tr>
							{/each}
						</tbody>
					</table>
				</div>
			</section>
		</div>
		{#if tache}
			<div class="cote"><PanneauTache t={tache} onfermer={() => (ouverte = null)} /></div>
		{/if}
	</div>
{/if}

<style>
	h1 {
		margin: 0 0 1rem;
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
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		min-width: 0;
	}
	.entete {
		display: flex;
		align-items: center;
		justify-content: space-between;
	}
	h2 {
		margin: 0 0 0.25rem;
		font-size: 1.05rem;
	}
	.plus {
		width: 2rem;
		height: 2rem;
		border-radius: 50%;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		font-size: 1.2rem;
		line-height: 1;
		cursor: pointer;
	}
	.plus[aria-expanded='true'] {
		background: var(--accent-clair);
	}
	.ajout {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		margin: 0.75rem 0;
	}
	.ajout select,
	.ajout input {
		flex: 1 1 10rem;
		width: auto;
		min-width: 0;
	}
	.ajout .large {
		flex-basis: 100%;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.chose {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		padding: 0.6rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.chose input {
		width: 1.1rem;
		height: 1.1rem;
		flex: none;
	}
	.corps {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.sous,
	.vide,
	.doux {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.vide {
		padding: 0.6rem 0;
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
		vertical-align: top;
	}
	th {
		font-size: 0.85rem;
		color: var(--texte-doux);
		font-weight: 600;
	}
	td a {
		color: inherit;
		font-weight: 600;
	}
	.nombre {
		text-align: right;
		white-space: nowrap;
	}
	.statuts {
		display: flex;
		flex-wrap: wrap;
		gap: 0.3rem;
	}
	.badge {
		display: inline-block;
		padding: 0.15rem 0.55rem;
		border-radius: 999px;
		font-size: 0.8rem;
		white-space: nowrap;
		border: 0;
		font-family: inherit;
	}
	.badge.retard {
		background: var(--erreur-fond);
		color: var(--corail);
	}
	.badge.a-facturer {
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.badge.provisoire {
		background: var(--corail);
		color: var(--carte);
		cursor: pointer;
	}
	@media (max-width: 800px) {
		.cote {
			position: static;
			max-width: none;
			order: -1;
		}
	}
</style>
