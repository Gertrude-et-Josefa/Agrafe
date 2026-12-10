<script>
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { supabase } from '#lib/supabase.js';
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
	const dae = $derived(ongletParOrigine('codes_dae'));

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
		if (appellations) chargerLignes(appellations.id).catch(() => {});
		if (dae) chargerLignes(dae.id).catch(() => {});
	});

	/** @param {string} cle */
	const optionsDae = (cle) => (dae ? (colonneCle(dae.id, cle)?.options ?? []) : []);
	const listeAppellations = $derived(
		appellations ? (base.lignes[appellations.id] ?? []).map((l) => ({ id: l.id, nom: nomLigne(l.id) })).sort((a, b) => a.nom.localeCompare(b.nom, 'fr')) : []
	);

	/** Codes repris de l'onglet Codes DAE (même appellation, couleur, contenant et, s'il est indiqué, type) @param {any} c */
	function codes(c) {
		if (!dae || !c.appellation_id) return { douane: '', interpro: '' };
		const col = (/** @type {string} */ k) => colonneCle(dae.id, k);
		const [ap, co, ct, ty, cd, ci] = ['appellation', 'couleur', 'contenant', 'type', 'code_douane', 'code_interpro'].map(col);
		const egal = (/** @type {any} */ a, /** @type {any} */ b) => String(a ?? '').trim().toLowerCase() === String(b ?? '').trim().toLowerCase();
		const l = (base.lignes[dae.id] ?? []).find(
			(x) =>
				ap && x.valeurs[ap.id] === c.appellation_id &&
				(!co || !c.couleur || egal(x.valeurs[co.id], c.couleur)) &&
				(!ct || !c.contenant || egal(x.valeurs[ct.id], c.contenant)) &&
				(!ty || !c.type || !x.valeurs[ty.id] || egal(x.valeurs[ty.id], c.type))
		);
		return { douane: l && cd ? String(l.valeurs[cd.id] ?? '') : '', interpro: l && ci ? String(l.valeurs[ci.id] ?? '') : '' };
	}

	function nouvelle() {
		edition = { nom: '', millesime: '', tav: '', appellation_id: '', couleur: '', type: '', contenant: '', format: '', bio: false };
	}

	async function enregistrer() {
		const e = edition;
		if (!e?.nom?.trim()) return;
		const valeurs = {
			nom: e.nom.trim(),
			millesime: e.millesime?.trim() || null,
			tav: e.tav === '' || e.tav === null ? null : Number(String(e.tav).replace(',', '.').replace('%', '')),
			appellation_id: e.appellation_id || null,
			couleur: e.couleur || null,
			type: e.type || null,
			contenant: e.contenant || null,
			format: e.format?.trim() || null,
			bio: !!e.bio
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
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	async function supprimer() {
		if (!edition?.id || !confirm(`Mettre la cuvée « ${edition.nom} » à la corbeille ?`)) return;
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
				<div><label for="cu-mil">Millésime</label><input id="cu-mil" bind:value={edition.millesime} /></div>
				<div><label for="cu-tav">TAV</label><input id="cu-tav" inputmode="decimal" bind:value={edition.tav} /></div>
				<div>
					<label for="cu-app">Appellation</label>
					<ChoixCreation id="cu-app" bind:value={edition.appellation_id} vide="Aucune" options={listeAppellations.map((a) => ({ id: a.id, libelle: a.nom }))} />
				</div>
				<div>
					<label for="cu-coul">Couleur</label>
					<input id="cu-coul" list="cu-couleurs" bind:value={edition.couleur} />
					<datalist id="cu-couleurs">{#each optionsDae('couleur') as o (o)}<option value={o}></option>{/each}</datalist>
				</div>
				<div>
					<label for="cu-type">Type</label>
					<input id="cu-type" list="cu-types" bind:value={edition.type} />
					<datalist id="cu-types">{#each optionsDae('type') as o (o)}<option value={o}></option>{/each}</datalist>
				</div>
				<div>
					<label for="cu-cont">Contenant</label>
					<input id="cu-cont" list="cu-contenants" bind:value={edition.contenant} />
					<datalist id="cu-contenants">{#each optionsDae('contenant') as o (o)}<option value={o}></option>{/each}</datalist>
				</div>
				<div><label for="cu-format">Format</label><input id="cu-format" bind:value={edition.format} /></div>
			</div>
			<label class="case"><input type="checkbox" bind:checked={edition.bio} /> Bio</label>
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
					<th scope="col">Cuvée</th><th scope="col">Millésime</th><th scope="col">TAV</th><th scope="col">Appellation</th><th scope="col">Couleur</th><th scope="col">Contenant</th>
					<th scope="col">Code douane</th><th scope="col">Code interpro</th><th scope="col"><span class="visuellement-cache">Actions</span></th>
				</tr>
			</thead>
			<tbody>
				{#each cuvees as c (c.id)}
					{@const k = codes(c)}
					<tr>
						<th scope="row">{c.nom}{#if c.bio} <span class="bio">Bio</span>{/if}</th>
						<td>{c.millesime ?? ''}</td>
						<td class="nowrap">{tav(c.tav)}</td>
						<td>{nomLigne(c.appellation_id)}</td>
						<td>{c.couleur ?? ''}</td>
						<td class="nowrap">{[c.contenant, c.format].filter(Boolean).join(' · ')}</td>
						<td>{#if k.douane}<span class="code">{k.douane}</span>{:else}<span class="manquant">Manquant</span>{/if}</td>
						<td>{#if k.interpro}<span class="code">{k.interpro}</span>{:else}<span class="manquant">Manquant</span>{/if}</td>
						<td class="droite">
							<button class="icone" aria-label="Modifier {c.nom}" title="Modifier" onclick={() => (edition = { ...c, tav: c.tav ?? '', appellation_id: c.appellation_id ?? '' })}>
								<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
							</button>
						</td>
					</tr>
				{:else}
					<tr><td colspan="9" class="doux">Aucune cuvée.</td></tr>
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
	.case {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		font-weight: 400;
	}
	.case input {
		width: 1.1rem;
		height: 1.1rem;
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
