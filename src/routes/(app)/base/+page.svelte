<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { espaceActif } from '#lib/espace.svelte.js';
	import {
		base,
		TYPES_COLONNES,
		ongletsActifs,
		colonnesDe,
		chargerLignes,
		texteCellule,
		nomLigne,
		creerOnglet,
		modifierBase,
		creerColonne,
		creerLigne,
		completerOptions
	} from '#lib/base.svelte.js';
	import ImportCSV from './ImportCSV.svelte';
	import AjoutAppellation from './AjoutAppellation.svelte';
	let ajoutAppellation = $state(false);

	let erreur = $state('');
	/** @type {string | null} */
	let actif = $state(null);
	let recherche = $state('');
	/** @type {Record<string, string>} */
	let filtres = $state({});
	let manquants = $state(false);
	let limite = $state(200);
	let chargement = $state(false);
	let importer = $state(false);

	const onglets = $derived(ongletsActifs());
	const onglet = $derived(onglets.find((o) => o.id === actif) ?? onglets[0] ?? null);
	const colonnes = $derived(onglet ? colonnesDe(onglet.id) : []);
	const lignes = $derived(onglet ? (base.lignes[onglet.id] ?? []) : []);

	$effect(() => {
		const o = onglet;
		if (!o) return;
		chargement = true;
		chargerLignes(o.id)
			.catch((e) => (erreur = messageErreur(e)))
			.finally(() => (chargement = false));
	});

	/** @param {string} id */
	function choisir(id) {
		actif = id;
		filtres = {};
		recherche = '';
		manquants = false;
		limite = 200;
		edition = null;
		ajoutColonne = null;
		colonneEditee = null;
	}

	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
	const filtrees = $derived.by(() => {
		const q = sansAccent(recherche.trim());
		return lignes.filter((l) => {
			for (const [col, v] of Object.entries(filtres)) if (v && String(l.valeurs[col] ?? '') !== v) return false;
			if (manquants && !colonnes.some((c) => l.valeurs[c.id] === undefined || l.valeurs[c.id] === null || l.valeurs[c.id] === '')) return false;
			if (q && !colonnes.some((c) => sansAccent(texteCellule(l, c)).includes(q))) return false;
			return true;
		});
	});
	const colonnesFiltre = $derived(colonnes.filter((c) => c.type === 'liste' || c.type === 'lien' || c.cle === 'appellation'));
	/** @param {any} c */
	const choixFiltre = (c) => {
		if (c.type !== 'lien') return [...new Set([...(c.options ?? []), ...lignes.map((l) => l.valeurs[c.id]).filter(Boolean)])].sort((a, b) => String(a).localeCompare(String(b), 'fr')).map((v) => ({ v: String(v), t: String(v) }));
		const ids = [...new Set(lignes.map((l) => l.valeurs[c.id]).filter(Boolean))];
		return ids.map((id) => ({ v: String(id), t: nomLigne(id) })).sort((a, b) => a.t.localeCompare(b.t, 'fr'));
	};

	// ------------------------------------------------ onglets
	let nouvelOnglet = $state('');
	let ajoutOnglet = $state(false);
	let renommage = $state('');
	let renommer = $state(false);

	// ------------------------------------------------ colonnes
	/** @type {{ nom: string, type: string, onglet_lie_id: string } | null} */
	let ajoutColonne = $state(null);
	/** @type {{ id: string } | null} */
	let colonneEditee = $state(null);
	let nomColonne = $state('');

	// ------------------------------------------------ lignes
	/** @type {{ id: string | null } | null} */
	let edition = $state(null);
	/** @type {Record<string, any>} */
	let saisies = $state({});

	/** @param {any} ligne */
	function editer(ligne) {
		edition = { id: ligne?.id ?? null };
		saisies = { ...(ligne?.valeurs ?? {}) };
	}

	async function enregistrerLigne() {
		if (!edition || !onglet) return;
		const e = edition;
		/** @type {Record<string, any>} */
		const valeurs = {};
		for (const c of colonnes) {
			let v = saisies[c.id];
			if (typeof v === 'string') v = v.trim();
			if (c.type === 'nombre' && v !== '' && v !== undefined && v !== null) v = Number(String(v).replace(',', '.'));
			if (v !== '' && v !== undefined && v !== null && !(typeof v === 'number' && isNaN(v))) valeurs[c.id] = v;
		}
		await agir(async () => {
			for (const c of colonnes.filter((c) => c.type === 'liste' && valeurs[c.id])) await completerOptions(c, [valeurs[c.id]]);
			if (e.id) await modifierBase('bases_lignes', e.id, { valeurs });
			else await creerLigne(onglet.id, valeurs);
			edition = null;
		});
	}

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	const crayon = 'M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3';
	const corbeille = 'M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12';
</script>

{#snippet icone(/** @type {string} */ d)}
	<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path {d} fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
{/snippet}

{#snippet saisie(/** @type {any} */ c, /** @type {string} */ id)}
	{#if c.type === 'liste'}
		<input {id} list="liste-{c.id}" bind:value={saisies[c.id]} />
		<datalist id="liste-{c.id}">{#each c.options as o (o)}<option value={o}></option>{/each}</datalist>
	{:else if c.type === 'lien'}
		<select {id} bind:value={saisies[c.id]}>
			<option value={undefined}></option>
			{#each (base.lignes[c.onglet_lie_id] ?? []).slice().sort((a, b) => nomLigne(a.id).localeCompare(nomLigne(b.id), 'fr')) as l (l.id)}
				<option value={l.id}>{nomLigne(l.id)}</option>
			{/each}
		</select>
	{:else}
		<input {id} inputmode={c.type === 'nombre' ? 'decimal' : undefined} bind:value={saisies[c.id]} />
	{/if}
{/snippet}

<div class="haut">
	<h1>Base de données</h1>
	{#if onglet}
		<div class="actions">
			<button class="bouton secondaire" onclick={() => (importer = true)}>Importer un CSV</button>
			{#if onglet.origine === 'appellations'}
				<button class="bouton" onclick={() => (ajoutAppellation = true)}>+ Appellation</button>
			{:else}
				<button class="bouton" onclick={() => editer(null)}>+ Ligne</button>
			{/if}
		</div>
	{/if}
</div>

{#if !base.disponible}
	<p class="message erreur">Base de données : la base n'est pas encore à jour (migration 13 à passer dans Supabase).</p>
{:else if espaceActif()?.pack !== 'viticole' && !onglets.length}
	<p class="doux">Aucun onglet.</p>
{/if}

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if base.disponible}
	<div class="onglets" role="tablist" aria-label="Onglets">
		{#each onglets as o (o.id)}
			{#if o.id === onglet?.id}
				<span class="onglet-actif">
					{#if renommer}
						<form class="mini" onsubmit={(e) => (e.preventDefault(), renommage.trim() && agir(async () => { await modifierBase('bases_onglets', o.id, { nom: renommage.trim() }); renommer = false; }))}>
							<label for="ren-onglet" class="visuellement-cache">Nom de l'onglet</label>
							<input id="ren-onglet" bind:value={renommage} />
							<button class="bouton" type="submit">OK</button>
							<button class="lien" type="button" onclick={() => (renommer = false)}>Annuler</button>
						</form>
					{:else}
						<button role="tab" aria-selected="true">{o.nom}</button>
						<button class="icone" aria-label="Renommer l'onglet" title="Renommer" onclick={() => ((renommage = o.nom), (renommer = true))}>{@render icone(crayon)}</button>
						<button
							class="icone"
							aria-label="Supprimer l'onglet"
							title="Supprimer"
							onclick={async () => (await confirmer(`Mettre l'onglet « ${o.nom} » à la corbeille ?`)) && agir(() => modifierBase('bases_onglets', o.id, { deleted_at: new Date().toISOString() }))}
						>{@render icone(corbeille)}</button>
					{/if}
				</span>
			{:else}
				<button role="tab" aria-selected="false" onclick={() => choisir(o.id)}>{o.nom}</button>
			{/if}
		{/each}
		{#if ajoutOnglet}
			<form class="mini" onsubmit={(e) => (e.preventDefault(), nouvelOnglet.trim() && agir(async () => { const o = await creerOnglet(nouvelOnglet); choisir(o.id); nouvelOnglet = ''; ajoutOnglet = false; }))}>
				<label for="nv-onglet" class="visuellement-cache">Nom du nouvel onglet</label>
				<input id="nv-onglet" bind:value={nouvelOnglet} />
				<button class="bouton" type="submit">OK</button>
				<button class="lien" type="button" onclick={() => (ajoutOnglet = false)}>Annuler</button>
			</form>
		{:else}
			<button class="lien plus-onglet" onclick={() => (ajoutOnglet = true)}>+ Onglet</button>
		{/if}
	</div>
{/if}

{#if onglet}
	<div class="filtres">
		<label for="rech-base" class="visuellement-cache">Rechercher</label>
		<input id="rech-base" class="recherche" type="search" placeholder="Rechercher" bind:value={recherche} />
		{#each colonnesFiltre as c (c.id)}
			<label class="filtre">
				{c.nom}
				<select bind:value={filtres[c.id]}>
					<option value="">Tous</option>
					{#each choixFiltre(c) as x (x.v)}<option value={x.v}>{x.t}</option>{/each}
				</select>
			</label>
		{/each}
		<button class="pastille" aria-pressed={manquants} onclick={() => (manquants = !manquants)}>Manquants</button>
	</div>

	<section class="carte">
		<div class="defile">
			<table>
				<thead>
					<tr>
						{#each colonnes as c (c.id)}
							<th scope="col">
								{#if colonneEditee?.id === c.id}
									<form class="mini" onsubmit={(e) => (e.preventDefault(), nomColonne.trim() && agir(async () => { await modifierBase('bases_colonnes', c.id, { nom: nomColonne.trim() }); colonneEditee = null; }))}>
										<label for="ren-col" class="visuellement-cache">Nom de la colonne</label>
										<input id="ren-col" bind:value={nomColonne} />
										<button class="icone" type="submit" aria-label="Enregistrer">✓</button>
										{#if colonnes.length > 1}
											<button class="icone" type="button" aria-label="Supprimer la colonne" title="Supprimer" onclick={async () => (await confirmer(`Supprimer la colonne « ${c.nom} » ?`)) && agir(async () => { await modifierBase('bases_colonnes', c.id, { deleted_at: new Date().toISOString() }); colonneEditee = null; })}>{@render icone(corbeille)}</button>
										{/if}
									</form>
								{:else}
									<button class="entete" onclick={() => ((colonneEditee = { id: c.id }), (nomColonne = c.nom))}>{c.nom}</button>
								{/if}
							</th>
						{/each}
						<th scope="col" class="droite">
							<button class="icone rond" aria-label="Ajouter une colonne" title="Ajouter une colonne" onclick={() => (ajoutColonne = { nom: '', type: 'texte', onglet_lie_id: '' })}>+</button>
						</th>
					</tr>
				</thead>
				<tbody>
					{#if ajoutColonne}
						<tr>
							<td colspan={colonnes.length + 1}>
								<form class="ajout-colonne" onsubmit={(e) => (e.preventDefault(), ajoutColonne && ajoutColonne.nom.trim() && (ajoutColonne.type !== 'lien' || ajoutColonne.onglet_lie_id) && agir(async () => { await creerColonne(onglet.id, /** @type {any} */ (ajoutColonne)); ajoutColonne = null; }))}>
									<label for="col-nom" class="visuellement-cache">Nom de la colonne</label>
									<input id="col-nom" bind:value={ajoutColonne.nom} placeholder="Nom de la colonne" />
									<label for="col-type" class="visuellement-cache">Type</label>
									<select id="col-type" bind:value={ajoutColonne.type}>
										{#each TYPES_COLONNES as t (t.valeur)}<option value={t.valeur}>{t.libelle}</option>{/each}
									</select>
									{#if ajoutColonne.type === 'lien'}
										<label for="col-lie" class="visuellement-cache">Onglet lié</label>
										<select id="col-lie" bind:value={ajoutColonne.onglet_lie_id}>
											<option value="" disabled></option>
											{#each onglets as o (o.id)}<option value={o.id}>{o.nom}</option>{/each}
										</select>
									{/if}
									<button class="bouton" type="submit">Ajouter</button>
									<button class="lien" type="button" onclick={() => (ajoutColonne = null)}>Annuler</button>
								</form>
							</td>
						</tr>
					{/if}
					{#if edition && !edition.id}
						<tr class="edition">
							{#each colonnes as c, i (c.id)}
								<td><label for="nv-{c.id}" class="visuellement-cache">{c.nom}</label>{@render saisie(c, 'nv-' + c.id)}</td>
							{/each}
							<td class="droite">
								<button class="bouton petit" onclick={enregistrerLigne}>OK</button>
								<button class="lien" onclick={() => (edition = null)}>Annuler</button>
							</td>
						</tr>
					{/if}
					{#each filtrees.slice(0, limite) as l (l.id)}
						{#if edition?.id === l.id}
							<tr class="edition">
								{#each colonnes as c (c.id)}
									<td><label for="ed-{c.id}" class="visuellement-cache">{c.nom}</label>{@render saisie(c, 'ed-' + c.id)}</td>
								{/each}
								<td class="droite">
									<button class="bouton petit" onclick={enregistrerLigne}>OK</button>
									<button class="icone" aria-label="Supprimer la ligne" title="Supprimer" onclick={async () => (await confirmer('Mettre cette ligne à la corbeille ?')) && agir(async () => { await modifierBase('bases_lignes', l.id, { deleted_at: new Date().toISOString() }); edition = null; })}>{@render icone(corbeille)}</button>
									<button class="lien" onclick={() => (edition = null)}>Annuler</button>
								</td>
							</tr>
						{:else}
							<tr>
								{#each colonnes as c (c.id)}
									{@const t = texteCellule(l, c)}
									<td>
										{#if !t && (c.type === 'code' || c.type === 'lien')}
											<span class="manquant">Manquant</span>
										{:else if c.type === 'lien'}
											<span class="puce">{t}</span>
										{:else if c.type === 'code' || c.type === 'nombre'}
											<span class="chiffres">{t}</span>
										{:else}
											{t}
										{/if}
									</td>
								{/each}
								<td class="droite"><button class="icone" aria-label="Modifier" title="Modifier" onclick={() => editer(l)}>{@render icone(crayon)}</button></td>
							</tr>
						{/if}
					{:else}
						<tr><td colspan={colonnes.length + 1} class="doux">{chargement ? 'Chargement…' : 'Aucune ligne.'}</td></tr>
					{/each}
				</tbody>
			</table>
		</div>
		{#if filtrees.length > limite}
			<button class="lien plus-lignes" onclick={() => (limite += 500)}>Afficher plus ({filtrees.length - limite})</button>
		{/if}
	</section>
{/if}

{#if ajoutAppellation && onglet}
	<AjoutAppellation ongletId={onglet.id} onfermer={() => (ajoutAppellation = false)} />
{/if}

{#if importer && onglet}
	<ImportCSV ongletId={onglet.id} onfermer={() => (importer = false)} />
{/if}

<style>
	h1 {
		margin: 0;
	}
	.haut {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.75rem;
	}
	.actions {
		display: flex;
		gap: 0.6rem;
		flex-wrap: wrap;
	}
	.onglets {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.1rem;
		margin: 1rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.onglets > button,
	.onglet-actif > button[role='tab'] {
		font: inherit;
		background: none;
		border: 0;
		padding: 0.6rem 0.9rem;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.onglet-actif {
		display: inline-flex;
		align-items: center;
		border-bottom: 3px solid var(--citron);
		margin-bottom: -1px;
	}
	.onglet-actif > button[role='tab'] {
		color: var(--encre);
		font-weight: 600;
	}
	.onglets .plus-onglet {
		color: var(--petrole);
	}
	.mini {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		padding: 0.25rem 0;
	}
	.mini input {
		width: 11rem;
	}
	.icone {
		flex: none;
		width: 2rem;
		height: 2rem;
		display: inline-grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
		font: inherit;
	}
	.icone.rond {
		border-radius: 50%;
		background: var(--erreur-fond);
		color: var(--petrole);
		font-size: 1.2rem;
	}
	.filtres {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.6rem;
		margin-bottom: 1rem;
	}
	.recherche {
		flex: 0 1 17rem;
		width: auto;
		min-width: 0;
	}
	.filtre {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		font-weight: 400;
		color: var(--texte-doux);
		margin: 0;
	}
	.filtre select {
		width: auto;
		max-width: 12rem;
	}
	.pastille {
		font: inherit;
		padding: 0.45rem 0.9rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.pastille[aria-pressed='true'] {
		border-color: var(--citron);
		background: var(--accent-clair);
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.5rem 1rem;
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
		vertical-align: middle;
	}
	th {
		font-size: 0.85rem;
		color: var(--texte-doux);
		font-weight: 600;
		white-space: nowrap;
	}
	.entete {
		font: inherit;
		background: none;
		border: 0;
		padding: 0;
		color: inherit;
		cursor: pointer;
	}
	.droite {
		text-align: right;
		white-space: nowrap;
	}
	.edition td {
		min-width: 8rem;
	}
	.edition input,
	.edition select {
		width: 100%;
		min-width: 6rem;
	}
	.puce {
		display: inline-block;
		padding: 0.15rem 0.6rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		white-space: nowrap;
	}
	.manquant {
		padding: 0.15rem 0.5rem;
		border-radius: 999px;
		background: var(--erreur-fond);
		color: var(--erreur);
		font-size: 0.8rem;
		font-weight: 600;
	}
	.chiffres {
		font-variant-numeric: tabular-nums;
	}
	.ajout-colonne {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
	}
	.ajout-colonne input,
	.ajout-colonne select {
		width: auto;
		flex: 1 1 10rem;
	}
	.plus-lignes {
		margin: 0.6rem 0;
	}
	.doux {
		color: var(--texte-doux);
	}
</style>
