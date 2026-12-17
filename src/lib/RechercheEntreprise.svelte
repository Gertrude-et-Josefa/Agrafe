<script>
	/**
	 * Recherche dans l'annuaire public des entreprises (base Sirene, API Recherche
	 * d'entreprises de l'État, gratuite et sans compte) pour pré-remplir une fiche.
	 * @type {{ depart?: string, onchoix: (infos: { nom: string, siren: string, siret: string, adresse: string, tva: string, pappers: string, statut: string }) => void, focus?: boolean, requete?: string | null }}
	 */
	let { depart = '', onchoix, focus = false, requete = null } = $props();

	// svelte-ignore state_referenced_locally
	let texte = $state(depart);
	/** @type {any[]} */
	let resultats = $state([]);
	let erreur = $state('');
	let cherche = $state(false);
	/** @type {ReturnType<typeof setTimeout> | undefined} */
	let minuteur;

	// L'annuaire masque certaines données (entreprises individuelles) : on ne les reprend pas
	/** @param {any} v */
	const diffusible = (v) => (typeof v === 'string' && !/NON.?DIFFUSIBLE|\[ND\]/i.test(v) ? v.trim() : '');

	// Texte fourni par un autre champ (le nom de l'entreprise) : pas de case de recherche ici
	$effect(() => {
		if (requete !== null) texte = requete;
	});
	$effect(() => {
		const q = texte.trim();
		clearTimeout(minuteur);
		if (q.length < 3) {
			resultats = [];
			return;
		}
		minuteur = setTimeout(() => chercher(q), 400);
	});

	/** @param {string} q */
	async function chercher(q) {
		cherche = true;
		erreur = '';
		try {
			const r = await fetch(`https://recherche-entreprises.api.gouv.fr/search?q=${encodeURIComponent(q)}&per_page=6`);
			if (!r.ok) throw new Error(String(r.status));
			const data = await r.json();
			if (texte.trim() === q) resultats = data.results ?? [];
		} catch {
			erreur = "L'annuaire des entreprises ne répond pas. Réessayez dans un instant.";
			resultats = [];
		} finally {
			cherche = false;
		}
	}

	/** Forme juridique d'après la catégorie juridique INSEE @param {string} code */
	function statut(code) {
		const c = String(code ?? '');
		// Seulement les correspondances certaines : rien n'est déduit d'un code approchant
		const exacts = { '1000': 'EI', '5720': 'SASU', '5710': 'SAS', '5498': 'EURL', '5499': 'SARL', '6598': 'EARL', '6597': 'SCEA', '6533': 'GAEC', '6540': 'SCI' };
		return /** @type {Record<string, string>} */ (exacts)[c] ?? '';
	}

	/** @param {any} e */
	function choisir(e) {
		const siege = e.siege ?? {};
		onchoix({
			nom: diffusible(e.nom_raison_sociale) || diffusible(e.nom_complet),
			siren: diffusible(e.siren),
			siret: diffusible(siege.siret),
			adresse: diffusible(siege.geo_adresse) || diffusible(siege.adresse),
			tva: '',
			pappers: diffusible(e.siren) ? `https://www.pappers.fr/entreprise/${e.siren}` : '',
			statut: statut(e.nature_juridique)
		});
		resultats = [];
	}
</script>

<div class="recherche">
	{#if requete === null}
		<label for="annuaire" class="visuellement-cache">Rechercher dans l'annuaire des entreprises</label>
		<!-- svelte-ignore a11y_autofocus -->
		<input id="annuaire" type="search" bind:value={texte} placeholder="Raison sociale, SIRET, Nom…" autocomplete="off" autofocus={focus} />
	{/if}
	{#if erreur}<p class="message erreur">{erreur}</p>{/if}
	{#if resultats.length}
		<ul class="resultats">
			{#each resultats as e (e.siren)}
				<li>
					<button type="button" onclick={() => choisir(e)}>
						<strong>{diffusible(e.nom_complet) || diffusible(e.nom_raison_sociale) || 'Non diffusible'}</strong>
						<span>{[diffusible(e.siege?.libelle_commune), diffusible(e.siege?.siret)].filter(Boolean).join(' · ')}</span>
					</button>
				</li>
			{/each}
		</ul>
	{:else if cherche}
		<p class="doux">Recherche…</p>
	{/if}
</div>

<style>
	.recherche label {
		margin-top: 0;
	}
	.resultats {
		list-style: none;
		margin: 0.4rem 0 0;
		padding: 0.3rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
		box-shadow: 0 8px 24px rgb(3 45 50 / 0.1);
	}
	.resultats button {
		width: 100%;
		display: flex;
		flex-direction: column;
		text-align: left;
		font: inherit;
		padding: 0.55rem 0.7rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: none;
		color: var(--petrole);
		cursor: pointer;
	}
	.resultats button:hover {
		background: var(--accent-clair);
	}
	.resultats span,
	.doux {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
</style>
