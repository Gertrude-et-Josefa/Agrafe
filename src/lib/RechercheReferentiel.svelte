<script>
	import { chercher, cepages, filtrer, valeursFiltres } from '#lib/referentielProduits.js';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Saisie d'un produit : code INAO ou libellé sans cépage, puis le cépage, puis confirmation.
	 * @type {{ espaceId: string, id?: string, onchoisir: (ligne: any) => void, onannuler?: () => void }}
	 */
	let { espaceId, id = 'recherche-ref', onchoisir, onannuler } = $props();

	let texte = $state('');
	/** @type {any[]} */
	let resultats = $state([]);
	/** @type {any | null} produit sans cépage choisi */
	let base = $state(null);
	/** @type {any[]} */
	let listeCepages = $state([]);
	let filtre = $state('');
	const sansAccent = (/** @type {string} */ t) => t.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
	const cepagesVus = $derived(listeCepages.filter((c) => sansAccent(`${c.cepage} ${c.code_inao}`).includes(sansAccent(filtre.trim()))));
	/** @type {any | null} ligne proposée, à confirmer */
	let proposee = $state(null);
	let cherche = $state(false);
	let erreur = $state('');
	/** @type {ReturnType<typeof setTimeout> | undefined} */
	let minuteur;
	// Filtres : SIQO, vignoble, couleur, type ; dès qu'un filtre est choisi, toutes les lignes (cépages compris)
	let filtres = $state({ siqo: '', vignoble: '', couleur: '', type: '' });
	/** @type {{ siqo: string[], vignoble: string[], couleur: string[], type: string[] }} */
	let listes = $state({ siqo: [], vignoble: [], couleur: [], type: [] });
	valeursFiltres().then((v) => (listes = v)).catch(() => {});
	const avecFiltre = $derived(Object.values(filtres).some(Boolean));
	$effect(() => {
		const f = { ...filtres };
		if (!Object.values(f).some(Boolean)) return;
		const t = texte;
		lancer(t, f);
	});
	/** @param {string} t @param {any} f */
	function lancer(t, f) {
		clearTimeout(minuteur);
		minuteur = setTimeout(async () => {
			cherche = true;
			try {
				resultats = await filtrer(espaceId, t, f);
				erreur = '';
			} catch (e) {
				erreur = messageErreur(e);
			} finally {
				cherche = false;
			}
		}, 250);
	}
	const FILTRES = /** @type {const} */ ([
		['siqo', 'SIQO'],
		['vignoble', 'Vignoble'],
		['couleur', 'Couleur'],
		['type', 'Type']
	]);

	const avecCepage = (/** @type {any} */ r) => r.cepage && r.cepage !== 'N/A';

	/** @param {string} v */
	function saisir(v) {
		texte = v;
		base = null;
		proposee = null;
		clearTimeout(minuteur);
		if (avecFiltre) return lancer(v, { ...filtres });
		if (v.trim().length < 2) {
			resultats = [];
			return;
		}
		minuteur = setTimeout(async () => {
			cherche = true;
			try {
				const r = await chercher(espaceId, v);
				if (texte === v) resultats = r;
				erreur = '';
			} catch (e) {
				erreur = messageErreur(e);
			} finally {
				cherche = false;
			}
		}, 250);
	}

	/** @param {any} r */
	async function choisirBase(r) {
		if (avecCepage(r)) {
			proposee = r;
			return;
		}
		try {
			const c = await cepages(espaceId, r.code_inao);
			if (!c.length) {
				proposee = r;
				return;
			}
			base = r;
			filtre = '';
			listeCepages = c;
		} catch (e) {
			erreur = messageErreur(e);
		}
	}
</script>

<div class="recherche">
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if proposee}
		<div class="confirmation" role="alertdialog" aria-label="Confirmer le produit">
			<p>Dans le référentiel, il s'agit sans doute de : <strong>{proposee.libelle}</strong> <span class="code">{proposee.code_inao}</span>. Vous confirmez ?</p>
			<div class="actions">
				<button type="button" class="lien" onclick={() => (proposee = null)}>Non</button>
				<button type="button" class="bouton" onclick={() => onchoisir(proposee)}>Oui</button>
			</div>
		</div>
	{:else if base}
		<div class="etape">
			<span class="choisi">{base.libelle} <span class="code">{base.code_inao}</span></span>
			<button type="button" class="lien" onclick={() => (base = null)}>Changer</button>
		</div>
		<label for="{id}-cepage" class="visuellement-cache">Cépage</label>
		<!-- svelte-ignore a11y_autofocus -->
		<input id="{id}-cepage" placeholder="Cépage" autocomplete="off" autofocus bind:value={filtre} />
		<ul class="liste" aria-label="Cépage">
			{#if !filtre.trim()}<li><button type="button" onclick={() => (proposee = base)}>Sans cépage</button></li>{/if}
			{#each cepagesVus as c (c.code_inao)}
				<li><button type="button" onclick={() => (proposee = c)}>{c.cepage} <span class="code">{c.code_inao}</span></button></li>
			{/each}
		</ul>
	{:else}
		<div class="filtres">
			{#each FILTRES as [cle, nom] (cle)}
				<label for="{id}-{cle}" class="visuellement-cache">{nom}</label>
				<select id="{id}-{cle}" bind:value={filtres[cle]} class:actif={filtres[cle]}>
					<option value="">{nom}</option>
					{#each listes[cle] as v (v)}<option value={v}>{v}</option>{/each}
				</select>
			{/each}
			{#if avecFiltre}<button type="button" class="lien" onclick={() => ((filtres = { siqo: '', vignoble: '', couleur: '', type: '' }), saisir(texte))}>Effacer</button>{/if}
		</div>
		<label for={id} class="visuellement-cache">Code INAO ou libellé</label>
		<input {id} placeholder="Code INAO ou libellé" autocomplete="off" value={texte} oninput={(e) => saisir(e.currentTarget.value)} />
		{#if resultats.length}
			<ul class="liste" aria-label="Produits du référentiel">
				{#each resultats as r (r.code_inao)}
					<li>
						<button type="button" onclick={() => choisirBase(r)}>
							{r.libelle} <span class="code">{r.code_inao}</span>
							{#if r.siqo}<span class="doux">{r.siqo}</span>{/if}
						</button>
					</li>
				{/each}
			</ul>
		{:else if (avecFiltre || texte.trim().length >= 2) && !cherche}
			<p class="doux">Aucun produit.</p>
		{/if}
	{/if}

	{#if onannuler}
		<div class="actions"><button type="button" class="lien" onclick={onannuler}>Annuler</button></div>
	{/if}
</div>

<style>
	.recherche {
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
	}
	.filtres {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem;
	}
	.filtres select {
		flex: 1 1 8rem;
		width: auto;
		padding: 0.4rem 0.55rem;
		font-size: 0.88rem;
		color: var(--texte-doux);
	}
	.filtres select.actif {
		color: var(--petrole);
		border-color: var(--citron);
		background: var(--accent-clair);
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
		max-height: 18rem;
		overflow-y: auto;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
	}
	.liste button {
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 0.5rem;
		width: 100%;
		text-align: left;
		padding: 0.55rem 0.75rem;
		border: 0;
		border-bottom: 1px solid var(--bord);
		background: none;
		color: var(--texte);
		font: inherit;
		cursor: pointer;
	}
	.liste li:last-child button {
		border-bottom: 0;
	}
	.liste button:hover,
	.liste button:focus-visible {
		background: var(--accent-clair);
	}
	.code {
		font-variant-numeric: tabular-nums;
		color: var(--texte-doux);
		font-size: 0.85em;
	}
	.etape {
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 0.75rem;
	}
	.choisi {
		font-weight: 600;
	}
	.confirmation {
		padding: 0.75rem 1rem;
		border: 1px solid var(--citron);
		border-radius: var(--rayon-champ);
		background: var(--carte);
	}
	.confirmation p {
		margin: 0 0 0.5rem;
	}
	.actions {
		display: flex;
		justify-content: flex-end;
		gap: 0.75rem;
	}
</style>
