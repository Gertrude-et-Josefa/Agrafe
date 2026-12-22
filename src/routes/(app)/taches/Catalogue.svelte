<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { messageErreur } from '#lib/erreurs.js';
	import { lireDuree, ecrireDuree } from '#lib/duree.js';
	import { nomEntreprise, nomClient } from '#lib/referentiel.svelte.js';
	import { taches, rythme, creerCatalogue, modifierTache, assigner, chargerTaches, pointsDe, enregistrerPoints, prochaineEcheance } from '#lib/taches.svelte.js';
	import Interrupteur from '#lib/Interrupteur.svelte';
	import { espaceActif } from '#lib/espace.svelte.js';
	import { DECLARATIONS } from '#lib/trames.js';
	import { acces, chargerAcces, modifierSite } from '#lib/acces.svelte.js';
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

	const viti = $derived(espaceActif()?.pack === 'viticole');

	// Assignation depuis le catalogue
	let assignation = $state(/** @type {{ choisies: string[], premiere: string, recherche: string } | null} */ (null));
	const sansAccent = (/** @type {string} */ t) => t.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
	const assignablesFiltrees = $derived.by(() => {
		const q = sansAccent(assignation?.recherche?.trim() ?? '');
		return q ? entreprisesAssignables.filter((e) => sansAccent(e.libelle).includes(q)) : entreprisesAssignables;
	});
	/** @param {string} id */
	function cocherEntreprise(id) {
		if (!assignation) return;
		assignation.choisies = assignation.choisies.includes(id) ? assignation.choisies.filter((x) => x !== id) : [...assignation.choisies, id];
	}
	function toutCocher() {
		if (!assignation) return;
		const ids = assignablesFiltrees.map((e) => e.id);
		const tous = ids.every((id) => assignation?.choisies.includes(id));
		assignation.choisies = tous ? assignation.choisies.filter((x) => !ids.includes(x)) : [...new Set([...assignation.choisies, ...ids])];
	}
	const entreprisesAssignables = $derived.by(() => {
		const actifs = new Set(clientsActifs().map((c) => c.id));
		const deja = new Set(edition?.id ? taches.assignations.filter((a) => a.catalogue_id === edition.id).map((a) => a.entreprise_id) : []);
		return referentiel.entreprises
			.filter((e) => !e.archived_at && actifs.has(e.client_id) && !deja.has(e.id))
			.map((e) => ({ id: e.id, libelle: e.nom === nomClient(e.client_id) ? e.nom : `${nomClient(e.client_id)} · ${e.nom}` }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'));
	});
	async function assignerIci() {
		if (!assignation?.choisies.length || (!assignation.premiere && edition?.recurrente && !edition?.special) || !edition?.id) return;
		try {
			// Revendication : les échéances viennent des règles des appellations, pas d'une date choisie
			for (const ent of assignation.choisies) await assigner(edition.id, ent, edition.recurrente || edition.special ? assignation.premiere || versChampJour(new Date()) : null);
			assignation = null;
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	/** @param {number} m */
	function basculerMois(m) {
		if (!edition) return;
		const l = edition.mois_exclus ?? [];
		edition.mois_exclus = l.includes(m) ? l.filter((/** @type {number} */ x) => x !== m) : [...l, m].sort((a, b) => a - b);
	}
	const MOIS_COURTS = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
	const MOIS_LONGS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

	// Nom des tâches : exemples concrets avec la prochaine échéance
	const exemplesNom = $derived.by(() => {
		const nom = edition?.nom?.trim() || 'Tâche';
		const annuel = edition?.frequence === 'annee';
		const d = new Date();
		const prec = new Date(d);
		if (annuel) prec.setFullYear(d.getFullYear() - 1);
		else prec.setMonth(d.getMonth() - (edition?.frequence === 'mois' ? Number(edition?.intervalle) || 1 : 1));
		const per = (/** @type {Date} */ x) => (annuel ? String(x.getFullYear()) : MOIS_LONGS[x.getMonth()]);
		return [
			{ valeur: 'aucune', exemple: nom },
			{ valeur: 'echeance', exemple: `${nom} ${per(d)}` },
			{ valeur: 'precedente', exemple: `${nom} ${per(prec)}` }
		];
	});

	/** Copie d'une tâche du catalogue */
	/** Duplique depuis la liste : on ouvre la tâche puis on la copie @param {any} c */
	async function dupliquerDepuisListe(c) {
		ouvrir(c);
		await dupliquer();
	}

	async function dupliquer() {
		if (!edition?.id) return;
		const { id, created_at, updated_at, deleted_at, archived_at, espace_id, duree, points, nouveauPoint, sites, ...reste } = edition;
		try {
			// champs vides du formulaire ('') : null pour la base
			const propre = Object.fromEntries(Object.entries(reste).map(([k, v]) => [k, v === '' ? null : v]));
			const c = await creerCatalogue({ ...propre, nom: `${edition.nom} (copie)` });
			if (taches.verification && points?.length) await enregistrerPoints(c.id, points.map((/** @type {any} */ p) => ({ libelle: p.libelle })));
			if (sites?.length) await enregistrerSites(c.id, sites);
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
	let rechercheCatalogue = $state('');
	const sansAccentCat = (/** @type {string} */ t) => t.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
	const listeFiltree = $derived(rechercheCatalogue.trim() ? liste.filter((c) => sansAccentCat(c.nom).includes(sansAccentCat(rechercheCatalogue.trim()))) : liste);
	const assignees = $derived(edition?.id ? taches.assignations.filter((a) => a.catalogue_id === edition.id) : []);

	/** @param {any | null} c */
	function ouvrir(c) {
		erreur = '';
		choisie = c?.id ?? null;
		edition = c
			? { ...c, jour_mois: c.jour_mois ?? '', mois_annee: c.mois_annee ?? '', duree: c.duree_forfait_min ? ecrireDuree(c.duree_forfait_min) : '', verification: !!c.verification, points: pointsDe(c.id).map((p) => ({ id: p.id, libelle: p.libelle })), nouveauPoint: '', sites: sitesDe(c.id) }
			: {
					nom: '',
					recurrente: false,
					frequence: 'mois',
					intervalle: 1,
					jour_mois: '',
					mois_annee: '',
					fin_type: 'jamais',
					fin_date: '',
					fin_nombre: '',
					periode: 'aucune',
					anticipation_jours: 7,
					comptage: 'reel',
					duree: '',
					justificatif_obligatoire: false,
					commandable: false,
					verification: false,
					points: [],
					nouveauPoint: '',
					sites: []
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
			...(e.special !== undefined ? { special: e.special || null } : {}),
			...(e.mois_exclus !== undefined ? { mois_exclus: e.recurrente && e.frequence === 'mois' ? e.mois_exclus : [] } : {}),
			recurrente: e.special ? false : e.recurrente,
			frequence: e.frequence,
			intervalle: Math.max(1, Number(e.intervalle) || 1),
			mois_annee: e.recurrente && e.frequence === 'annee' && Number(e.mois_annee) >= 1 ? Number(e.mois_annee) : null,
			jour_mois: e.recurrente && (e.frequence === 'mois' || e.frequence === 'annee') && Number(e.jour_mois) >= 1 ? Math.min(31, Number(e.jour_mois)) : null,
			fin_type: e.recurrente ? e.fin_type : 'jamais',
			fin_date: e.recurrente && e.fin_type === 'date' && e.fin_date ? e.fin_date : null,
			fin_nombre: e.recurrente && e.fin_type === 'nombre' && e.fin_nombre ? Number(e.fin_nombre) : null,
			periode: e.recurrente ? e.periode : 'aucune',
			anticipation_jours: Math.max(0, Number(e.anticipation_jours) || 0),
			comptage: e.comptage,
			duree_forfait_min: minutes,
			justificatif_obligatoire: e.justificatif_obligatoire,
			commandable: e.commandable,
			...(taches.verification ? { verification: !!e.verification } : {})
		};
		// un point tapé sans avoir appuyé sur Entrée est gardé aussi
		if (e.nouveauPoint?.trim()) ajouterPoint();
		const points = (e.points ?? []).map((/** @type {any} */ p) => ({ id: p.id, libelle: p.libelle }));
		const sitesChoisis = [...(e.sites ?? [])];
		erreur = '';
		try {
			if (e.id) {
				await modifierTache('taches_catalogue', e.id, valeurs);
				if (taches.verification) await enregistrerPoints(e.id, points);
				await enregistrerSites(e.id, sitesChoisis);
				// la base a pu replanifier les occurrences à venir
				await chargerTaches(taches.espaceId);
			}
			else {
				const c = await creerCatalogue(valeurs);
				if (taches.verification && points.length) await enregistrerPoints(c.id, points);
				await enregistrerSites(c.id, sitesChoisis);
				choisie = c.id;
				edition = { ...c, duree: e.duree, verification: !!c.verification, points: pointsDe(c.id).map((p) => ({ id: p.id, libelle: p.libelle })), nouveauPoint: '', sites: sitesDe(c.id) };
			}
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	// Sites (Référentiel > Sites) qui servent à cette tâche
	$effect(() => {
		taches.espaceId;
		chargerAcces();
	});
	/** @param {string} catId */
	const sitesDe = (catId) => acces.sites.filter((x) => (x.catalogues ?? []).includes(catId)).map((x) => x.id);
	/** @param {string} catId @param {string[]} choisis */
	async function enregistrerSites(catId, choisis) {
		if (!acces.sitesDisponibles) return;
		for (const site of acces.sites) {
			const avait = (site.catalogues ?? []).includes(catId);
			const veut = choisis.includes(site.id);
			if (avait === veut) continue;
			await modifierSite(site, { catalogues: veut ? [...(site.catalogues ?? []), catId] : site.catalogues.filter((/** @type {string} */ x) => x !== catId) });
		}
	}
	/** @param {string} siteId */
	function basculerSite(siteId) {
		const l = edition.sites ?? [];
		edition.sites = l.includes(siteId) ? l.filter((/** @type {string} */ x) => x !== siteId) : [...l, siteId];
	}

	function ajouterPoint() {
		const l = edition?.nouveauPoint?.trim();
		if (!l) return;
		edition.points = [...edition.points, { libelle: l }];
		edition.nouveauPoint = '';
	}
	/** @param {number} i */
	function retirerPoint(i) {
		edition.points = edition.points.filter((/** @type {any} */ _p, /** @type {number} */ j) => j !== i);
	}

	async function archiver() {
		if (!edition?.id || !(await confirmer(`Archiver « ${edition.nom} » ? Elle n'est plus proposée ; les tâches déjà créées restent.`))) return;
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
	<div class="liste-col" class:pleine={!edition}>
		{#if liste.length > 8}
			<label for="cat-rech" class="visuellement-cache">Rechercher une tâche</label>
			<input id="cat-rech" type="search" class="recherche" placeholder="Rechercher une tâche" bind:value={rechercheCatalogue} />
		{/if}
		<ul class="liste">
			{#each listeFiltree as c (c.id)}
				<li class="element">
					<button class:actif={c.id === choisie} onclick={() => ouvrir(c)}>
						<strong>{c.nom}</strong>
						<span>{c.special ? (DECLARATIONS.find(([k]) => k === c.special)?.[1] ?? 'Déclaration') : c.recurrente ? 'Récurrente' : 'Ponctuelle'} · {c.comptage === 'forfait' ? `forfait ${ecrireDuree(c.duree_forfait_min ?? 0)}` : 'temps réel'}</span>
					</button>
					<button type="button" class="dupliquer" aria-label="Dupliquer {c.nom}" title="Dupliquer" onclick={() => dupliquerDepuisListe(c)}>
						<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M9 9h10v10H9zM5 15V5h10" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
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
					<button type="button" role="radio" aria-checked={!edition.recurrente && !edition.special} onclick={() => ((edition.recurrente = false), (edition.special = null))}>Ponctuelle</button>
					<button type="button" role="radio" aria-checked={edition.recurrente && !edition.special} onclick={() => ((edition.recurrente = true), (edition.special = null))}>Récurrente</button>
					{#if viti || edition.special}
						<button type="button" role="radio" aria-checked={!!edition.special} onclick={() => ((edition.recurrente = false), (edition.special ||= 'revendication'))}>Déclaration</button>
					{/if}
				</div>

				{#if edition.recurrente && !edition.special}
					<div class="regle">
						<span class="nom-regle">Répéter</span>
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
						</div>

						{#if edition.frequence === 'mois' || edition.frequence === 'annee'}
							<span class="nom-regle">Échéance</span>
							<div class="ligne">
								<span>le</span>
								<label for="ca-jour" class="visuellement-cache">Jour</label>
								<select id="ca-jour" class="auto" bind:value={edition.jour_mois}>
									<option value="">{edition.frequence === 'annee' ? 'jour' : 'jour de la 1re échéance'}</option>
									{#each Array.from({ length: 31 }, (_, i) => i + 1) as j (j)}<option value={j}>{j}</option>{/each}
								</select>
								{#if edition.frequence === 'annee'}
									<label for="ca-mois" class="visuellement-cache">Mois</label>
									<select id="ca-mois" class="auto" bind:value={edition.mois_annee}>
										<option value="">mois</option>
										{#each MOIS_LONGS as m, i (m)}<option value={i + 1}>{m}</option>{/each}
									</select>
								{:else}
									<span>du mois</span>
								{/if}
							</div>
						{/if}

						{#if edition.frequence === 'mois'}
							<span class="nom-regle">Sauf</span>
							<div class="choix-nom mois-exclus" role="group" aria-label="Sauf">
								{#each MOIS_LONGS as m, i (m)}
									<button type="button" role="checkbox" aria-checked={(edition.mois_exclus ?? []).includes(i + 1)} onclick={() => basculerMois(i + 1)}>{MOIS_COURTS[i]}</button>
								{/each}
							</div>
						{/if}

						<span class="nom-regle">Fin</span>
						<div class="ligne">
							<div class="segments" role="radiogroup" aria-label="Fin">
								<button type="button" role="radio" aria-checked={edition.fin_type === 'jamais'} onclick={() => (edition.fin_type = 'jamais')}>Jamais</button>
								<button type="button" role="radio" aria-checked={edition.fin_type === 'date'} onclick={() => (edition.fin_type = 'date')}>Date</button>
								<button type="button" role="radio" aria-checked={edition.fin_type === 'nombre'} onclick={() => (edition.fin_type = 'nombre')}>Après</button>
							</div>
							{#if edition.fin_type === 'date'}
								<label for="ca-fin-date" class="visuellement-cache">Date de fin</label>
								<input id="ca-fin-date" class="auto" type="date" bind:value={edition.fin_date} />
							{:else if edition.fin_type === 'nombre'}
								<label for="ca-fin-n" class="visuellement-cache">Nombre de fois</label>
								<input id="ca-fin-n" class="court" type="number" min="1" bind:value={edition.fin_nombre} />
								<span>fois</span>
							{/if}
						</div>

						<span class="nom-regle">Nom des tâches</span>
						<div class="choix-nom" role="radiogroup" aria-label="Nom des tâches">
							{#each exemplesNom as x (x.valeur)}
								<button type="button" role="radio" aria-checked={edition.periode === x.valeur} onclick={() => (edition.periode = x.valeur)}>{x.exemple}</button>
							{/each}
						</div>

						<span class="nom-regle">Sur l'Accueil</span>
						<div class="ligne">
							<label for="ca-ant" class="visuellement-cache">Jours avant l'échéance</label>
							<input id="ca-ant" class="court" type="number" min="0" max="365" bind:value={edition.anticipation_jours} />
							<span>jours avant l'échéance</span>
						</div>
					</div>
				{:else if edition.special}
					<div class="regle">
						<label class="nom-regle" for="ca-dec">Déclaration</label>
						<div class="ligne">
							<select id="ca-dec" class="auto" bind:value={edition.special}>
								{#each DECLARATIONS as [k, n] (k)}<option value={k}>{n}</option>{/each}
							</select>
						</div>
						<span class="nom-regle">Sur l'Accueil</span>
						<div class="ligne">
							<label for="ca-ant-r" class="visuellement-cache">Jours avant l'échéance</label>
							<input id="ca-ant-r" class="court" type="number" min="0" max="365" bind:value={edition.anticipation_jours} />
							<span>jours avant l'échéance</span>
						</div>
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

				{#if acces.sitesDisponibles && acces.sites.length && !edition.special}
					<fieldset class="sites-tache">
						<legend>Sites</legend>
						<div class="sites-choix">
							{#each acces.sites as site (site.id)}
								<button type="button" class="site-choix" aria-pressed={(edition.sites ?? []).includes(site.id)} onclick={() => basculerSite(site.id)}>{site.type}</button>
							{/each}
						</div>
					</fieldset>
				{/if}

				{#if taches.verification}
					<span class="espace-haut"></span>
					<Interrupteur bind:checked={edition.verification} libelle="Vérification" />
					{#if edition.verification}
						<ul class="points">
							{#each edition.points as p, i (p.id ?? 'n' + i)}
								<li>
									<span class="case-modele" aria-hidden="true"></span>
									<label for="pt-{i}" class="visuellement-cache">Point de contrôle {i + 1}</label>
									<input id="pt-{i}" bind:value={p.libelle} />
									<button type="button" class="icone" aria-label="Retirer ce point" title="Retirer" onclick={() => retirerPoint(i)}>
										<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
									</button>
								</li>
							{/each}
							<li>
								<span class="case-modele" aria-hidden="true"></span>
								<label for="pt-nouveau" class="visuellement-cache">Nouveau point de contrôle</label>
								<input id="pt-nouveau" bind:value={edition.nouveauPoint} placeholder="Point de contrôle" onkeydown={(ev) => ev.key === 'Enter' && (ev.preventDefault(), ajouterPoint())} />
								<button type="button" class="icone" aria-label="Ajouter ce point" title="Ajouter" disabled={!edition.nouveauPoint?.trim()} onclick={ajouterPoint}>+</button>
							</li>
						</ul>
					{/if}
				{/if}

				{#if edition.id && !edition.special}
					<span class="titre">Clients</span>
					<div class="pastilles">
						{#each assignees as a (a.id)}
							<a class="pastille" href="/clients/{a.client_id}?onglet={a.entreprise_id}&sous=taches">{nomEntreprise(a.entreprise_id) || nomClient(a.client_id)}</a>
						{/each}
						{#if !assignation}
							<button type="button" class="pastille ajout" onclick={() => (assignation = { choisies: [], premiere: prochaineEcheance(edition.id), recherche: '' })}>+ Assigner</button>
						{/if}
					</div>
					{#if assignation}
						<div class="multi">
							<div class="multi-tete">
								<label for="ca-rech" class="visuellement-cache">Rechercher une entreprise</label>
								<input id="ca-rech" type="search" bind:value={assignation.recherche} placeholder="Rechercher" />
								<button type="button" class="lien" onclick={toutCocher}>{assignablesFiltrees.length && assignablesFiltrees.every((e) => assignation?.choisies.includes(e.id)) ? 'Tout décocher' : 'Tout cocher'}</button>
							</div>
							<div class="multi-liste" role="group" aria-label="Entreprises">
								{#each assignablesFiltrees as e (e.id)}
									<label class="multi-ligne" class:cochee={assignation.choisies.includes(e.id)}>
										<input type="checkbox" checked={assignation.choisies.includes(e.id)} onchange={() => cocherEntreprise(e.id)} />
										<span>{e.libelle}</span>
									</label>
								{:else}
									<p class="vide-multi">Aucune entreprise.</p>
								{/each}
							</div>
							<div class="ligne">
								{#if edition.recurrente && !edition.special}
									<label for="ca-prem" class="lib-prem">Première échéance</label>
									<input id="ca-prem" class="auto" type="date" bind:value={assignation.premiere} />
								{/if}
								<button type="button" class="bouton secondaire" disabled={!assignation.choisies.length || (!assignation.premiere && edition.recurrente && !edition.special)} onclick={assignerIci}>
									Assigner{assignation.choisies.length > 1 ? ` (${assignation.choisies.length})` : ''}
								</button>
								<button type="button" class="lien" onclick={() => (assignation = null)}>Annuler</button>
							</div>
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
	.liste-col.pleine {
		flex: 1 1 100%;
		max-width: none;
	}
	.liste-col.pleine .liste {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(min(100%, 230px), 1fr));
		gap: 0.5rem;
	}
	.recherche {
		width: 100%;
		max-width: 22rem;
		box-sizing: border-box;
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
	.element {
		position: relative;
	}
	.liste .element .dupliquer {
		position: absolute;
		top: 50%;
		transform: translateY(-50%);
		right: 0.4rem;
		width: 1.8rem;
		height: 1.8rem;
		padding: 0;
		display: grid;
		place-items: center;
		border: 1px solid var(--bord);
		border-radius: 50%;
		background: var(--carte);
		color: var(--texte-doux);
		opacity: 0;
		transition: opacity 0.15s;
	}
	.element:hover .dupliquer,
	.element:focus-within .dupliquer {
		opacity: 1;
	}
	.liste .element .dupliquer:hover {
		color: var(--petrole);
		border-color: var(--petrole);
	}
	@media (hover: none) {
		.liste .element .dupliquer {
			opacity: 1;
		}
	}
	.liste button {
		width: 100%;
		display: flex;
		flex-direction: column;
		text-align: left;
		font: inherit;
		font-size: 0.92rem;
		line-height: 1.3;
		gap: 0.1rem;
		padding: 0.5rem 2.6rem 0.5rem 0.75rem;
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
		font-size: 0.8rem;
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
	.regle {
		display: grid;
		grid-template-columns: max-content 1fr;
		align-items: center;
		gap: 0.75rem 1.25rem;
		margin-top: 1rem;
		padding: 1rem;
		border-radius: var(--rayon);
		background: var(--fond, var(--gris-bleute));
	}
	.regle .ligne {
		margin-top: 0;
	}
	.nom-regle {
		font-weight: 600;
		font-size: 0.9rem;
	}
	.choix-nom {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
	}
	.choix-nom button {
		font: inherit;
		padding: 0.45rem 0.85rem;
		border: 1px solid var(--bord);
		border-radius: 999px;
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.mois-exclus button {
		padding: 0.35rem 0.6rem;
		min-width: 3.2rem;
	}
	.choix-nom button[aria-checked='true'] {
		border-color: var(--citron);
		background: var(--accent-clair);
		font-weight: 600;
	}
	@media (max-width: 600px) {
		.regle {
			grid-template-columns: 1fr;
			gap: 0.35rem;
		}
		.regle .ligne,
		.regle .choix-nom {
			margin-bottom: 0.6rem;
		}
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
	.multi {
		display: flex;
		flex-direction: column;
		gap: 0.5rem;
		padding: 0.75rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
	}
	.multi-tete {
		display: flex;
		align-items: center;
		gap: 0.75rem;
	}
	.multi-tete input {
		flex: 1;
		width: auto;
	}
	.multi-liste {
		max-height: 16rem;
		overflow-y: auto;
		display: flex;
		flex-direction: column;
		gap: 0.15rem;
	}
	.multi-ligne {
		display: flex;
		align-items: center;
		gap: 0.55rem;
		padding: 0.35rem 0.5rem;
		border-radius: var(--rayon-champ);
		font-weight: 400;
		margin: 0;
		cursor: pointer;
	}
	.multi-ligne:hover {
		background: var(--gris-bleute);
	}
	.multi-ligne.cochee {
		background: var(--accent-clair);
	}
	.multi-ligne input {
		flex: none;
		width: 1.1rem;
		height: 1.1rem;
		padding: 0;
	}
	.lib-prem {
		margin: 0;
		font-size: 0.9rem;
	}
	.vide-multi {
		margin: 0;
		color: var(--texte-doux);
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
	.points .icone {
		border: none;
		background: none;
		padding: 0.25rem;
		color: var(--texte-doux);
		font-size: 1.2rem;
		line-height: 1;
		cursor: pointer;
	}
	.points .icone:disabled {
		opacity: 0.35;
		cursor: default;
	}
	.points {
		list-style: none;
		margin: 0;
		padding: 0 0 0 2.6rem;
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
	}
	.points li {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}
	.points input {
		flex: 1;
		min-width: 0;
	}
	.sites-tache {
		border: 0;
		padding: 0;
		margin: 0.6rem 0 0.6rem;
	}
	.sites-tache legend {
		font-weight: 600;
		font-size: 0.9rem;
		margin-bottom: 0.35rem;
		padding: 0;
	}
	.sites-choix {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
	}
	.site-choix {
		font: inherit;
		font-size: 0.85rem;
		padding: 0.25rem 0.75rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.site-choix[aria-pressed='true'] {
		background: var(--petrole);
		border-color: var(--petrole);
		color: #fff;
		font-weight: 600;
	}
	.espace-haut {
		display: block;
		height: 0.25rem;
	}
	.case-modele {
		flex: none;
		width: 1rem;
		height: 1rem;
		border: 1.5px solid var(--bord);
		border-radius: 4px;
	}
</style>
