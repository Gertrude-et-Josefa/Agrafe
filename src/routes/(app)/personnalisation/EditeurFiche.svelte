<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { ref } from '#lib/referentiel.svelte.js';
	import {
		fiches,
		typesDe,
		rubriquesDe,
		champsDe,
		optionsDe,
		TYPES_CHAMPS,
		libelleType,
		avecChoix,
		creerFicheType,
		dupliquerFicheType,
		mettreParDefaut,
		creerRubrique,
		creerChamp,
		creerOption,
		modifier,
		mettreALaCorbeille,
		fichesUtilisantOption,
		retirerOption
	} from '#lib/fiches.svelte.js';

	/** @type {{ cible: 'client' | 'entreprise' }} */
	let { cible } = $props();

	let erreur = $state('');
	/** @type {string | null} */
	let choisie = $state(null);
	const types = $derived(typesDe(cible));
	const fiche = $derived(types.find((f) => f.id === choisie) ?? types.find((f) => f.par_defaut) ?? types[0] ?? null);

	/** Saisie en cours : { quoi, id, valeur, type? } */
	/** @type {{ quoi: string, id: string, valeur: string, type?: string } | null} */
	let saisie = $state(null);
	/** @type {string | null} rubrique où l'on ajoute un champ */
	let ajoutDans = $state(null);
	let nouveauChamp = $state({ nom: '', type: 'texte', choix: '' });
	let nouveauChoix = $state('');
	/** @type {string | null} */
	let choixOuvert = $state(null);
	let voirArchives = $state(false);

	/** Retrait d'un choix utilisé : une ligne par fiche concernée */
	/** @type {{ option: any, lignes: { cible_id: string, nom: string, action: string, par: string }[], tous: string, tousPar: string } | null} */
	let retrait = $state(null);

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	function valider() {
		const s = saisie;
		if (!s || !s.valeur.trim()) return;
		agir(async () => {
			if (s.quoi === 'nouvelle-fiche') {
				const f = await creerFicheType(cible, s.valeur);
				choisie = f.id;
			} else if (s.quoi === 'nouvelle-rubrique' && fiche) {
				await creerRubrique(fiche.id, s.valeur);
			} else if (s.quoi === 'fiches_types' || s.quoi === 'rubriques' || s.quoi === 'options_champs') {
				await modifier(s.quoi, s.id, s.quoi === 'options_champs' ? { libelle: s.valeur.trim() } : { nom: s.valeur.trim() });
			} else if (s.quoi === 'champs') {
				await modifier('champs', s.id, { nom: s.valeur.trim(), ...(s.type ? { type: s.type } : {}) });
			}
			saisie = null;
		});
	}

	/** @param {string} rubriqueId */
	function ajouterChamp(rubriqueId) {
		if (!nouveauChamp.nom.trim()) return;
		agir(async () => {
			const c = await creerChamp(rubriqueId, nouveauChamp.nom, nouveauChamp.type);
			if (avecChoix(nouveauChamp.type))
				for (const l of nouveauChamp.choix.split(/[\n,;]/).map((x) => x.trim()).filter(Boolean))
					if (!optionsDe(c.id).some((o) => o.libelle.toLowerCase() === l.toLowerCase())) await creerOption(c.id, l);
			nouveauChamp = { nom: '', type: 'texte', choix: '' };
			ajoutDans = null;
		});
	}

	/** @param {any} champ @param {number} sens */
	function deplacer(champ, sens) {
		const liste = champsDe(champ.rubrique_id, voirArchives);
		const i = liste.findIndex((c) => c.id === champ.id);
		const autre = liste[i + sens];
		if (!autre) return;
		agir(async () => {
			const a = champ.ordre === autre.ordre ? i + 1 : champ.ordre;
			const b = champ.ordre === autre.ordre ? i + 1 + sens : autre.ordre;
			await modifier('champs', champ.id, { ordre: b });
			await modifier('champs', autre.id, { ordre: a });
			fiches.champs = [...fiches.champs].sort((x, y) => x.ordre - y.ordre);
		});
	}

	/** @param {any} option */
	function demanderRetrait(option) {
		agir(async () => {
			const cibles = await fichesUtilisantOption(option);
			if (!cibles.length) {
				await retirerOption(option.id, []);
				return;
			}
			const nom = (/** @type {string} */ id) =>
				ref.entreprises.find((e) => e.id === id)?.nom ?? ref.clients.find((c) => c.id === id)?.nom ?? 'Fiche';
			retrait = {
				option,
				lignes: cibles.map((id) => ({ cible_id: id, nom: nom(id), action: 'remplacer', par: '' })),
				tous: 'remplacer',
				tousPar: ''
			};
		});
	}

	function appliquerATous() {
		if (!retrait) return;
		for (const l of retrait.lignes) {
			l.action = retrait.tous;
			l.par = retrait.tousPar;
		}
	}

	function validerRetrait() {
		const r = retrait;
		if (!r) return;
		if (r.lignes.some((l) => l.action === 'remplacer' && !l.par)) {
			erreur = 'Choisissez par quoi remplacer.';
			return;
		}
		agir(async () => {
			await retirerOption(
				r.option.id,
				r.lignes.map((l) => ({ cible_id: l.cible_id, action: l.action, par: l.action === 'remplacer' ? l.par : null }))
			);
			retrait = null;
		});
	}

	/** @param {any} f */
	async function supprimerFiche(f) {
		if (!(await confirmer(`Supprimer la fiche type « ${f.nom} » ? Les entreprises qui l'utilisent passent sur la fiche par défaut.`))) return;
		agir(async () => {
			await mettreALaCorbeille('fiches_types', f.id);
			choisie = null;
		});
	}
</script>

{#snippet icone(/** @type {string} */ chemin)}
	<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d={chemin} fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
{/snippet}
{#snippet champSaisie(/** @type {string} */ libelle)}
	<form class="saisie" onsubmit={(e) => (e.preventDefault(), valider())}>
		<label for="saisie" class="visuellement-cache">{libelle}</label>
		<!-- svelte-ignore a11y_autofocus -->
		<input id="saisie" value={saisie?.valeur ?? ''} oninput={(e) => saisie && (saisie.valeur = e.currentTarget.value)} autofocus />
		<button class="bouton" type="submit">OK</button>
		<button class="lien" type="button" onclick={() => (saisie = null)}>Annuler</button>
	</form>
{/snippet}

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if cible === 'entreprise'}
	<div class="pastilles">
		{#each types as f (f.id)}
			<button class="pastille" class:on={fiche?.id === f.id} aria-pressed={fiche?.id === f.id} onclick={() => (choisie = f.id)}>{f.nom}{f.par_defaut ? ' ★' : ''}</button>
		{/each}
		{#if saisie?.quoi === 'nouvelle-fiche'}
			{@render champSaisie('Nom de la fiche type')}
		{:else}
			<button class="pastille ajout" onclick={() => (saisie = { quoi: 'nouvelle-fiche', id: '', valeur: '' })}>+ Fiche type</button>
		{/if}
	</div>
{/if}

{#if fiche}
	<section class="carte">
		<div class="titre">
			{#if saisie?.quoi === 'fiches_types'}
				{@render champSaisie('Nom de la fiche type')}
			{:else}
				<h2>{fiche.nom}</h2>
				<button class="icone" aria-label="Renommer la fiche type" title="Renommer" onclick={() => (saisie = { quoi: 'fiches_types', id: fiche.id, valeur: fiche.nom })}>{@render icone('M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4')}</button>
				{#if cible === 'entreprise'}
					<button class="icone" aria-label="Dupliquer la fiche type" title="Dupliquer" onclick={() => agir(async () => (choisie = await dupliquerFicheType(fiche.id)))}>{@render icone('M9 9h11v11H9zM5 15V6a2 2 0 0 1 2-2h9')}</button>
					<button class="icone" class:etoile={fiche.par_defaut} aria-pressed={fiche.par_defaut} aria-label="Fiche par défaut" title="Par défaut" onclick={() => !fiche.par_defaut && agir(() => mettreParDefaut(fiche.id))}>
						<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z" fill={fiche.par_defaut ? 'currentColor' : 'none'} stroke="currentColor" stroke-width="1.6" stroke-linejoin="round" /></svg>
					</button>
					{#if !fiche.par_defaut}
						<button class="icone" aria-label="Supprimer la fiche type" title="Supprimer" onclick={() => supprimerFiche(fiche)}>{@render icone('M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13')}</button>
					{/if}
				{/if}
			{/if}
		</div>

		<div class="defile">
			<table>
				<thead>
					<tr>
						<th scope="col"><span class="visuellement-cache">Ordre</span></th>
						<th scope="col">Champ</th>
						<th scope="col" class="col-type">Type</th>
						<th scope="col">Choix</th>
						<th scope="col" class="centre">Client</th>
						<th scope="col"><span class="visuellement-cache">Actions</span></th>
					</tr>
				</thead>
				<tbody>
					{#each rubriquesDe(fiche.id) as r (r.id)}
						<tr class="rubrique">
							<th colspan="6" scope="colgroup">
								{#if saisie?.quoi === 'rubriques' && saisie.id === r.id}
									{@render champSaisie('Nom de la rubrique')}
								{:else}
									<span class="nom-rubrique">{r.nom}</span>
									<button class="icone" aria-label="Renommer la rubrique {r.nom}" title="Renommer" onclick={() => (saisie = { quoi: 'rubriques', id: r.id, valeur: r.nom })}>{@render icone('M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4')}</button>
									<button class="icone plus" aria-label="Ajouter un champ dans {r.nom}" title="Ajouter un champ" onclick={() => (ajoutDans = ajoutDans === r.id ? null : r.id)}>{@render icone('M12 5v14M5 12h14')}</button>
									{#if !champsDe(r.id, true).length}
										<button class="icone" aria-label="Supprimer la rubrique {r.nom}" title="Supprimer" onclick={() => agir(() => mettreALaCorbeille('rubriques', r.id))}>{@render icone('M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13')}</button>
									{/if}
								{/if}
							</th>
						</tr>
						{#each champsDe(r.id, voirArchives) as c, i (c.id)}
							<tr class:archive={c.archived_at}>
								<td class="ordre">
									<button class="mini" aria-label="Monter {c.nom}" disabled={i === 0} onclick={() => deplacer(c, -1)}>↑</button>
									<button class="mini" aria-label="Descendre {c.nom}" disabled={i === champsDe(r.id, voirArchives).length - 1} onclick={() => deplacer(c, 1)}>↓</button>
								</td>
								<td>
									{#if saisie?.quoi === 'champs' && saisie.id === c.id}
										<form class="saisie" onsubmit={(e) => (e.preventDefault(), valider())}>
											<label for="s-champ" class="visuellement-cache">Nom du champ</label>
											<input id="s-champ" bind:value={saisie.valeur} />
											{#if !c.cle}
												<label for="s-type" class="visuellement-cache">Type</label>
												<select id="s-type" bind:value={saisie.type}>
													{#each TYPES_CHAMPS as t (t.valeur)}<option value={t.valeur}>{t.libelle}</option>{/each}
												</select>
											{/if}
											<button class="bouton" type="submit">OK</button>
											<button class="lien" type="button" onclick={() => (saisie = null)}>Annuler</button>
										</form>
									{:else}
										<strong>{c.nom}</strong>
										<span class="type-mobile">{libelleType(c.type)}</span>
									{/if}
								</td>
								<td class="doux col-type">{libelleType(c.type)}</td>
								<td>
									{#if avecChoix(c.type)}
										<div class="choix">
											<button class="deroule" aria-expanded={choixOuvert === c.id} onclick={() => ((choixOuvert = choixOuvert === c.id ? null : c.id), (nouveauChoix = ''))}>
												{optionsDe(c.id).length} choix ▾
											</button>
											{#if choixOuvert === c.id}
												<div class="menu-choix">
													<ul>
														{#each optionsDe(c.id) as o (o.id)}
															<li>
																{#if saisie?.quoi === 'options_champs' && saisie.id === o.id}
																	{@render champSaisie('Nom du choix')}
																{:else}
																	<span>{o.libelle}</span>
																	<button class="icone" aria-label="Renommer {o.libelle}" onclick={() => (saisie = { quoi: 'options_champs', id: o.id, valeur: o.libelle })}>{@render icone('M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4')}</button>
																	<button class="icone" aria-label="Supprimer {o.libelle}" onclick={() => demanderRetrait(o)}>{@render icone('M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13')}</button>
																{/if}
															</li>
														{/each}
													</ul>
													<form class="ajout-choix" onsubmit={(e) => (e.preventDefault(), nouveauChoix.trim() && agir(async () => { await creerOption(c.id, nouveauChoix); nouveauChoix = ''; }))}>
														<label for="nc-{c.id}" class="visuellement-cache">Nouveau choix</label>
														<input id="nc-{c.id}" bind:value={nouveauChoix} placeholder="Nouveau choix" />
														<button class="bouton" type="submit" aria-label="Ajouter le choix">+</button>
													</form>
												</div>
											{/if}
										</div>
									{/if}
								</td>
								<td class="centre">
									<button
										class="oeil"
										class:on={c.visible_client}
										aria-pressed={c.visible_client}
										aria-label={c.visible_client ? 'Visible du client' : 'Masqué au client'}
										title={c.visible_client ? 'Visible du client' : 'Masqué au client'}
										onclick={() => agir(() => modifier('champs', c.id, { visible_client: !c.visible_client }))}
									>
										{#if c.visible_client}
											{@render icone('M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z')}
										{:else}
											{@render icone('M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12zM4 4l16 16')}
										{/if}
									</button>
								</td>
								<td class="droite">
									<button class="icone" aria-label="Modifier {c.nom}" title="Modifier" onclick={() => (saisie = { quoi: 'champs', id: c.id, valeur: c.nom, type: c.type })}>{@render icone('M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4')}</button>
									{#if c.archived_at}
										<button class="lien" onclick={() => agir(() => modifier('champs', c.id, { archived_at: null }))}>Désarchiver</button>
									{:else}
										<button class="icone" aria-label="Archiver {c.nom}" title="Archiver" onclick={() => agir(() => modifier('champs', c.id, { archived_at: new Date().toISOString() }))}>{@render icone('M3 4h18v5H3zM5 9v10h14V9M10 13h4')}</button>
									{/if}
								</td>
							</tr>
						{/each}
						{#if ajoutDans === r.id}
							<tr>
								<td></td>
								<td colspan="5">
									<form class="ajout-champ" onsubmit={(e) => (e.preventDefault(), ajouterChamp(r.id))}>
										<div>
											<label for="nc-nom">Nouveau champ</label>
											<!-- svelte-ignore a11y_autofocus -->
											<input id="nc-nom" bind:value={nouveauChamp.nom} autofocus />
										</div>
										<div>
											<label for="nc-type">Type</label>
											<select id="nc-type" bind:value={nouveauChamp.type}>
												{#each TYPES_CHAMPS as t (t.valeur)}<option value={t.valeur}>{t.libelle}</option>{/each}
											</select>
										</div>
										{#if avecChoix(nouveauChamp.type)}
											<div class="large">
												<label for="nc-choix">Choix</label>
												<input id="nc-choix" bind:value={nouveauChamp.choix} placeholder="SAS, SARL, EARL" />
											</div>
										{/if}
										<button class="bouton" type="submit" disabled={!nouveauChamp.nom.trim()}>Ajouter</button>
									</form>
								</td>
							</tr>
						{/if}
					{/each}
				</tbody>
			</table>
		</div>

		<div class="bas">
			{#if saisie?.quoi === 'nouvelle-rubrique'}
				{@render champSaisie('Nom de la rubrique')}
			{:else}
				<button class="bouton secondaire" onclick={() => (saisie = { quoi: 'nouvelle-rubrique', id: '', valeur: '' })}>+ Nouvelle rubrique</button>
			{/if}
			{#if fiches.champs.some((c) => c.archived_at && rubriquesDe(fiche.id).some((r) => r.id === c.rubrique_id))}
				<button class="lien doux" onclick={() => (voirArchives = !voirArchives)}>{voirArchives ? 'Masquer' : 'Voir'} les champs archivés</button>
			{/if}
		</div>
	</section>
{/if}

{#if retrait}
	<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && (retrait = null)}>
		<div class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-retrait">
			<h2 id="titre-retrait">Supprimer « {retrait.option.libelle} »</h2>
			<div class="tous">
				<span>Pour toutes</span>
				<label for="r-tous" class="visuellement-cache">Action pour toutes</label>
				<select id="r-tous" bind:value={retrait.tous}>
					<option value="remplacer">Remplacer</option>
					<option value="conserver">Conserver</option>
					<option value="supprimer">Supprimer</option>
				</select>
				{#if retrait.tous === 'remplacer'}
					<label for="r-tous-par" class="visuellement-cache">Remplacer par, pour toutes</label>
					<select id="r-tous-par" bind:value={retrait.tousPar}>
						<option value=""></option>
						{#each optionsDe(retrait.option.champ_id).filter((o) => o.id !== retrait?.option.id) as o (o.id)}<option value={o.id}>{o.libelle}</option>{/each}
					</select>
				{/if}
				<button class="bouton secondaire" type="button" onclick={appliquerATous}>Appliquer à toutes</button>
			</div>
			<div class="defile">
				<table>
					<thead><tr><th scope="col">Fiche</th><th scope="col">Action</th><th scope="col">Remplacer par</th></tr></thead>
					<tbody>
						{#each retrait.lignes as l, i (l.cible_id)}
							<tr>
								<th scope="row">{l.nom}</th>
								<td>
									<label for="r-a-{i}" class="visuellement-cache">Action pour {l.nom}</label>
									<select id="r-a-{i}" bind:value={l.action}>
										<option value="remplacer">Remplacer</option>
										<option value="conserver">Conserver</option>
										<option value="supprimer">Supprimer</option>
									</select>
								</td>
								<td>
									{#if l.action === 'remplacer'}
										<label for="r-p-{i}" class="visuellement-cache">Remplacer par</label>
										<select id="r-p-{i}" bind:value={l.par}>
											<option value=""></option>
											{#each optionsDe(retrait.option.champ_id).filter((o) => o.id !== retrait?.option.id) as o (o.id)}<option value={o.id}>{o.libelle}</option>{/each}
										</select>
									{/if}
								</td>
							</tr>
						{/each}
					</tbody>
				</table>
			</div>
			<div class="actions">
				<span class="espace"></span>
				<button class="bouton secondaire" type="button" onclick={() => (retrait = null)}>Annuler</button>
				<button class="bouton" type="button" onclick={validerRetrait}>Valider</button>
			</div>
		</div>
	</div>
{/if}

<style>
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
		margin-bottom: 1rem;
	}
	.pastille {
		font: inherit;
		padding: 0.4rem 0.9rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.pastille.on {
		border-color: var(--citron);
		background: var(--accent-clair);
		font-weight: 600;
	}
	.pastille.ajout {
		border-style: dashed;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 1rem;
		min-width: 0;
	}
	.titre {
		display: flex;
		align-items: center;
		gap: 0.2rem;
		flex-wrap: wrap;
	}
	h2 {
		margin: 0 0.5rem 0 0;
		font-size: 1.4rem;
	}
	.icone {
		width: 2.1rem;
		height: 2.1rem;
		display: inline-grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
		vertical-align: middle;
	}
	.icone:hover {
		background: var(--gris-bleute);
	}
	.icone.plus {
		background: #ffe4d9;
	}
	.icone.etoile {
		color: var(--petrole);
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
		padding: 0.55rem 0.6rem;
		border-bottom: 1px solid var(--bord);
		vertical-align: middle;
	}
	thead th {
		font-size: 0.8rem;
		color: var(--texte-doux);
		font-weight: 600;
	}
	.rubrique th {
		padding-top: 1.1rem;
		border-bottom: 0;
	}
	.nom-rubrique {
		font-weight: 700;
		margin-right: 0.3rem;
	}
	.centre {
		text-align: center;
	}
	.droite {
		text-align: right;
		white-space: nowrap;
	}
	.doux {
		color: var(--texte-doux);
	}
	.archive {
		opacity: 0.55;
	}
	.ordre {
		white-space: nowrap;
		width: 1%;
	}
	.mini {
		font: inherit;
		width: 1.6rem;
		height: 1.6rem;
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.mini:disabled {
		opacity: 0.25;
		cursor: default;
	}
	.oeil {
		width: 2.3rem;
		height: 2.3rem;
		display: inline-grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.oeil.on {
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.choix {
		position: relative;
	}
	.deroule {
		font: inherit;
		padding: 0.35rem 0.7rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
		white-space: nowrap;
	}
	.menu-choix {
		margin-top: 0.4rem;
		width: 15rem;
		padding: 0.4rem;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: 0 8px 24px rgb(3 45 50 / 0.12);
	}
	.menu-choix ul {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.menu-choix li {
		display: flex;
		align-items: center;
		gap: 0.1rem;
		padding-left: 0.5rem;
	}
	.menu-choix li span {
		flex: 1;
	}
	.ajout-choix {
		display: flex;
		gap: 0.35rem;
		margin-top: 0.35rem;
		padding-top: 0.4rem;
		border-top: 1px solid var(--bord);
	}
	.ajout-choix input {
		padding: 0.4rem 0.6rem;
	}
	.ajout-choix .bouton {
		padding: 0.4rem 0.8rem;
	}
	.saisie {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		align-items: center;
	}
	.saisie input,
	.saisie select {
		width: auto;
		flex: 1 1 9rem;
		padding: 0.45rem 0.65rem;
	}
	.saisie .bouton {
		padding: 0.45rem 0.9rem;
	}
	.ajout-champ {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 160px), 1fr));
		gap: 0.6rem;
		align-items: end;
		padding: 0.75rem;
		border: 1px dashed var(--bord);
		border-radius: var(--rayon);
	}
	.ajout-champ label {
		margin-top: 0;
	}
	.ajout-champ .large {
		grid-column: 1 / -1;
	}
	.bas {
		display: flex;
		flex-wrap: wrap;
		gap: 1rem;
		align-items: center;
	}
	.type-mobile {
		display: none;
	}
	@media (max-width: 600px) {
		.col-type {
			display: none;
		}
		.type-mobile {
			display: block;
			font-size: 0.8rem;
			color: var(--texte-doux);
		}
		.ordre .mini {
			width: 1.3rem;
		}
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
		max-width: 640px;
		max-height: 90vh;
		overflow: auto;
		display: flex;
		flex-direction: column;
		gap: 1rem;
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
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
	.espace {
		flex: 1;
	}
</style>
