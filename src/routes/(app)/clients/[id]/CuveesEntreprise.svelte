<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { supabase } from '#lib/supabase.js';
	import { chargerTaches } from '#lib/taches.svelte.js';
	import { labels, chargerLabels, nomLabel } from '#lib/labels.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { base, ongletParOrigine, colonneCle, chargerLignes, nomLigne } from '#lib/base.svelte.js';

	/** @type {{ entreprise: any }} */
	let { entreprise } = $props();

	let erreur = $state('');
	/** @type {any[]} */
	let cuvees = $state([]);
	/** @type {any | null} */
	let edition = $state(null);

	const appellations = $derived(ongletParOrigine('appellations'));
	const cepagesOnglet = $derived(ongletParOrigine('cepages'));
	const CONTENANTS = [
		['Moins de 2 L', 'nc8_moins_2l'],
		['2 à 10 L', 'nc8_2_10l'],
		['Plus de 10 L', 'nc8_plus_10l']
	];

	$effect(() => {
		const id = entreprise.id;
		supabase
			.from('cuvees')
			.select('*')
			.eq('entreprise_id', id)
			.is('deleted_at', null)
			.order('nom')
			.then(({ data, error }) => {
				if (error) erreur = messageErreur(error);
				else cuvees = data ?? [];
			});
	});
	$effect(() => {
		chargerLabels();
	});
	$effect(() => {
		if (appellations) chargerLignes(appellations.id).catch(() => {});
		if (cepagesOnglet) chargerLignes(cepagesOnglet.id).catch(() => {});
	});

	/** Valeur d'une colonne (par son rôle) sur une ligne de la base Appellations @param {string | null} ligneId @param {string} cle */
	function valeur(ligneId, cle) {
		if (!appellations || !ligneId) return '';
		const col = colonneCle(appellations.id, cle);
		const l = (base.lignes[appellations.id] ?? []).find((x) => x.id === ligneId);
		return col && l ? String(l.valeurs[col.id] ?? '') : '';
	}
	const listeAppellations = $derived(
		appellations
			? (base.lignes[appellations.id] ?? [])
					.map((l) => ({ id: l.id, libelle: nomLigne(l.id), detail: [valeur(l.id, 'siqo'), valeur(l.id, 'code_inao')].filter(Boolean).join(' · ') }))
					.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'))
			: []
	);
	const listeCepages = $derived(
		cepagesOnglet ? (base.lignes[cepagesOnglet.id] ?? []).map((l) => ({ id: l.id, nom: nomLigne(l.id) })).sort((a, b) => a.nom.localeCompare(b.nom, 'fr')) : []
	);

	/** Codes de la cuvée, repris de sa ligne d'appellation @param {any} c */
	function codes(c) {
		const nc8 = CONTENANTS.find(([nom]) => nom === c.contenant)?.[1];
		return {
			nc8: nc8 ? valeur(c.appellation_id, nc8) : '',
			interpro: valeur(c.appellation_id, 'code_interpro'),
			drm: valeur(c.appellation_id, 'code_drm')
		};
	}

	/** @param {string | null | undefined} texte */
	const millesimesDe = (texte) => [...new Set((String(texte ?? '').match(/\d{4}/g) ?? []).map(Number))].sort();
	// la colonne millesimes existe (migration 31) ?
	const colonneMillesimes = $derived(cuvees.length === 0 || 'millesimes' in (cuvees[0] ?? {}));

	function nouvelle() {
		edition = { nom: '', millesime: '', tav: '', appellation_id: '', contenant: '', format: '', bio: false, cepages: [], labels: [] };
	}

	async function enregistrer() {
		const e = edition;
		if (!e?.nom?.trim()) return;
		const valeurs = {
			nom: e.nom.trim(),
			// plusieurs millésimes possibles : « 2025, 2026 »
			millesime: millesimesDe(e.millesime).join(', ') || null,
			...(colonneMillesimes ? { millesimes: millesimesDe(e.millesime) } : {}),
			tav: e.tav === '' || e.tav === null ? null : Number(String(e.tav).replace(',', '.').replace('%', '')),
			appellation_id: e.appellation_id || null,
			couleur: valeur(e.appellation_id, 'couleur') || null,
			type: valeur(e.appellation_id, 'type') || null,
			contenant: e.contenant || null,
			cepages: e.cepages ?? [],
			format: e.format?.trim() || null,
			bio: !!e.bio,
			...(labels.disponibles && labels.espaceId ? { labels: e.labels ?? [] } : {})
		};
		erreur = '';
		try {
			if (e.id) {
				const { error } = await supabase.from('cuvees').update(valeurs).eq('id', e.id);
				if (error) throw error;
				Object.assign(/** @type {any} */ (cuvees.find((c) => c.id === e.id)), valeurs);
			} else {
				const { data, error } = await supabase
					.from('cuvees')
					.insert({ ...valeurs, espace_id: entreprise.espace_id, entreprise_id: entreprise.id, client_id: entreprise.client_id })
					.select()
					.single();
				if (error) throw error;
				cuvees = [...cuvees, data].sort((a, b) => a.nom.localeCompare(b.nom, 'fr'));
			}
			edition = null;
			// nouvelles appellations ou millésimes : les revendications suivent
			chargerTaches(entreprise.espace_id).catch(() => {});
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	async function supprimer() {
		if (!edition?.id || !(await confirmer(`Mettre la cuvée « ${edition.nom} » à la corbeille ?`))) return;
		const id = edition.id;
		const { error } = await supabase.from('cuvees').update({ deleted_at: new Date().toISOString() }).eq('id', id);
		if (error) erreur = messageErreur(error);
		else {
			cuvees = cuvees.filter((c) => c.id !== id);
			edition = null;
		}
	}

	const tav = (/** @type {any} */ v) => (v === null || v === undefined ? '' : `${String(v).replace('.', ',')} %`);
</script>

<div class="barre">
	<button class="bouton" onclick={nouvelle}>+ Nouvelle cuvée</button>
</div>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if edition}
	<section class="carte formulaire">
		<form onsubmit={(ev) => (ev.preventDefault(), enregistrer())}>
			<div class="grille">
				<div><label for="cu-nom">Cuvée</label><input id="cu-nom" bind:value={edition.nom} /></div>
				<div><label for="cu-mil">Millésimes</label><input id="cu-mil" bind:value={edition.millesime} placeholder="2025, 2026" /></div>
				<div><label for="cu-tav">TAV</label><input id="cu-tav" inputmode="decimal" bind:value={edition.tav} /></div>
				<div>
					<label for="cu-app">Appellation</label>
					<ChoixCreation id="cu-app" bind:value={edition.appellation_id} vide="Aucune" options={listeAppellations} />
				</div>
				<div>
					<label for="cu-cont">Contenant</label>
					<select id="cu-cont" bind:value={edition.contenant}>
						<option value=""></option>
						{#each CONTENANTS as [nom] (nom)}<option value={nom}>{nom}</option>{/each}
					</select>
				</div>
				<div><label for="cu-format">Format</label><input id="cu-format" bind:value={edition.format} /></div>
			</div>
			{#if listeCepages.length}
				<span class="titre-champ">Cépages</span>
				<div class="cepages">
					{#each listeCepages as cp (cp.id)}
						<label class="pastille-choix" class:choisi={edition.cepages?.includes(cp.id)}>
							<input
								type="checkbox"
								class="visuellement-cache"
								checked={edition.cepages?.includes(cp.id)}
								onchange={(ev) => (edition.cepages = ev.currentTarget.checked ? [...(edition.cepages ?? []), cp.id] : edition.cepages.filter((/** @type {string} */ x) => x !== cp.id))}
							/>
							{cp.nom}
						</label>
					{/each}
				</div>
			{/if}
			<span class="titre-champ">Labels</span>
			<div class="cepages">
				<label class="pastille-choix" class:choisi={edition.bio}>
					<input type="checkbox" class="visuellement-cache" bind:checked={edition.bio} />
					Bio
				</label>
				{#each labels.liste as lb (lb.id)}
					<label class="pastille-choix" class:choisi={edition.labels?.includes(lb.id)}>
						<input
							type="checkbox"
							class="visuellement-cache"
							checked={edition.labels?.includes(lb.id)}
							onchange={(ev) => (edition.labels = ev.currentTarget.checked ? [...(edition.labels ?? []), lb.id] : (edition.labels ?? []).filter((/** @type {string} */ x) => x !== lb.id))}
						/>
						{lb.nom}
					</label>
				{/each}
				<a class="pastille-choix lien-ref" href="/documents?onglet=labels">+ Label</a>
			</div>
			<div class="actions">
				{#if edition.id}<button type="button" class="lien danger" onclick={supprimer}>Supprimer</button>{/if}
				<span class="espace"></span>
				<button type="button" class="lien" onclick={() => (edition = null)}>Annuler</button>
				<button type="submit" class="bouton">Enregistrer</button>
			</div>
		</form>
	</section>
{/if}

<section class="carte">
	<div class="defile">
		<table>
			<thead>
				<tr>
					<th scope="col">Cuvée</th><th scope="col">Millésimes</th><th scope="col">TAV</th><th scope="col">Appellation</th><th scope="col">Contenant</th><th scope="col">Cépages</th>
					<th scope="col">NC8</th><th scope="col">Code interpro</th><th scope="col">Code DRM</th><th scope="col"><span class="visuellement-cache">Actions</span></th>
				</tr>
			</thead>
			<tbody>
				{#each cuvees as c (c.id)}
					{@const k = codes(c)}
					<tr>
						<th scope="row">{c.nom}{#if c.bio} <span class="bio">Bio</span>{/if}{#each c.labels ?? [] as id (id)}{#if nomLabel(id)} <span class="bio">{nomLabel(id)}</span>{/if}{/each}</th>
						<td>{c.millesime ?? ''}</td>
						<td class="nowrap">{tav(c.tav)}</td>
						<td>{nomLigne(c.appellation_id)}</td>
						<td class="nowrap">{[c.contenant, c.format].filter(Boolean).join(' · ')}</td>
						<td>{(c.cepages ?? []).map((/** @type {string} */ id) => nomLigne(id)).filter(Boolean).join(', ')}</td>
						<td>{#if k.nc8}<span class="code">{k.nc8}</span>{:else}<span class="manquant">Manquant</span>{/if}</td>
						<td>{#if k.interpro}<span class="code">{k.interpro}</span>{:else}<span class="manquant">Manquant</span>{/if}</td>
						<td>{#if k.drm}<span class="code">{k.drm}</span>{:else}<span class="manquant">Manquant</span>{/if}</td>
						<td class="droite">
							<button class="icone" aria-label="Modifier {c.nom}" title="Modifier" onclick={() => (edition = { ...c, tav: c.tav ?? '', appellation_id: c.appellation_id ?? '', cepages: [...(c.cepages ?? [])], labels: [...(c.labels ?? [])] })}>
								<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
							</button>
						</td>
					</tr>
				{:else}
					<tr><td colspan="10" class="doux">Aucune cuvée.</td></tr>
				{/each}
			</tbody>
		</table>
	</div>
</section>

<style>
	.barre {
		display: flex;
		justify-content: flex-end;
		margin: 1rem 0;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.5rem 1rem;
		margin-bottom: 1rem;
	}
	.formulaire {
		padding: 1rem 1.25rem;
	}
	.grille {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0 1rem;
	}
	.titre-champ {
		display: block;
		font-weight: 600;
		margin: 0.75rem 0 0.35rem;
	}
	.cepages {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
	}
	.pastille-choix {
		margin: 0;
		padding: 0.3rem 0.75rem;
		border: 1px solid var(--bord);
		border-radius: 999px;
		background: var(--carte);
		font-weight: 400;
		cursor: pointer;
	}
	.pastille-choix.choisi {
		border-color: var(--citron);
		background: var(--accent-clair);
		font-weight: 600;
	}
	.actions {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		margin-top: 1rem;
	}
	.espace {
		flex: 1;
	}
	.danger {
		color: var(--erreur);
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
	}
	thead th {
		font-size: 0.85rem;
		color: var(--texte-doux);
		white-space: nowrap;
	}
	tbody th {
		white-space: nowrap;
	}
	.nowrap {
		white-space: nowrap;
	}
	.lien-ref {
		border-style: dashed;
		text-decoration: none;
		color: inherit;
	}
	.bio {
		padding: 0.1rem 0.5rem;
		border-radius: 999px;
		background: var(--accent-clair);
		font-size: 0.75rem;
		font-weight: 400;
	}
	.code {
		color: var(--texte-doux);
		font-variant-numeric: tabular-nums;
	}
	.manquant {
		padding: 0.15rem 0.5rem;
		border-radius: 999px;
		background: var(--erreur-fond);
		color: var(--erreur);
		font-size: 0.8rem;
		font-weight: 600;
	}
	.droite {
		text-align: right;
	}
	.icone {
		width: 2rem;
		height: 2rem;
		display: inline-grid;
		place-items: center;
		border: 0;
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.doux {
		color: var(--texte-doux);
	}
</style>
