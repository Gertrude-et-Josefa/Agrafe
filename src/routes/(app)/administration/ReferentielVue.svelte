<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { valeursFiltres } from '#lib/referentielProduits.js';

	/** Référentiel viticole, en lecture seule (administratrices). Les mises à jour se font dans Supabase. */
	let texte = $state('');
	/** @type {any[]} */
	let lignes = $state([]);
	let total = $state(0);
	let erreur = $state('');
	let minuteur = 0;

	let filtres = $state({ siqo: '', vignoble: '', couleur: '', type: '' });
	let avecPack = $state(false);
	/** @type {{ siqo: string[], vignoble: string[], couleur: string[], type: string[] }} */
	let listes = $state({ siqo: [], vignoble: [], couleur: [], type: [] });
	valeursFiltres().then((v) => (listes = v)).catch(() => {});
	const FILTRES = /** @type {const} */ ([
		['siqo', 'SIQO'],
		['vignoble', 'Vignoble'],
		['couleur', 'Couleur'],
		['type', 'Type']
	]);
	const avecFiltre = $derived(Object.values(filtres).some(Boolean) || avecPack);

	$effect(() => {
		const q = texte.trim();
		const f = { ...filtres };
		const p = avecPack;
		clearTimeout(minuteur);
		minuteur = window.setTimeout(() => charger(q, f, p), 300);
		return () => clearTimeout(minuteur);
	});

	/** @param {string} q @param {Record<string, string>} f @param {boolean} pack */
	async function charger(q, f, pack) {
		let r = supabase.from('referentiel_viticole').select('*', { count: 'exact' }).order('appellation').order('code_inao').limit(200);
		for (const [cle, v] of Object.entries(f)) if (v) r = r.eq(cle, v);
		if (pack) r = r.or('code_negociant.not.is.null,nc8_moins_2l.not.is.null,categorie_accise.not.is.null');
		if (q) {
			const motif = `%${q.replace(/[%_,()]/g, ' ')}%`;
			r = r.or(`code_inao.ilike.${motif},appellation.ilike.${motif},libelle.ilike.${motif},code_negociant.ilike.${motif}`);
		}
		const { data, count, error } = await r;
		if (error) erreur = messageErreur(error);
		else {
			erreur = '';
			lignes = data ?? [];
			total = count ?? 0;
		}
	}

	const COLONNES = [
		['code_inao', 'Code INAO'],
		['siqo', 'SIQO'],
		['appellation', 'Appellation'],
		['vignoble', 'Vignoble'],
		['libelle', 'Libellé'],
		['couleur', 'Couleur'],
		['cepage', 'Cépage'],
		['type', 'Type'],
		['code_negociant', 'Code négociant'],
		['nc8_moins_2l', 'NC8 moins de 2 L'],
		['nc8_2_10l', 'NC8 2 à 10 L'],
		['nc8_plus_10l', 'NC8 plus de 10 L'],
		['interpro_moins_2l', 'Interpro moins de 2 L'],
		['interpro_2_10l', 'Interpro 2 à 10 L'],
		['interpro_plus_10l', 'Interpro plus de 10 L'],
		['categorie_accise', 'Catégorie accise']
	];
</script>

<section class="carte vue">
	<div class="tete">
		<h2>Référentiel viticole</h2>
		<span class="doux">{total.toLocaleString('fr-FR')} {total > 1 ? 'lignes' : 'ligne'}</span>
	</div>
	<label for="rech-ref" class="visuellement-cache">Rechercher</label>
	<input id="rech-ref" type="search" placeholder="Rechercher" bind:value={texte} />
	<div class="filtres">
		{#each FILTRES as [cle, nom] (cle)}
			<label for="fr-{cle}" class="visuellement-cache">{nom}</label>
			<select id="fr-{cle}" bind:value={filtres[cle]} class:actif={filtres[cle]}>
				<option value="">{nom}</option>
				{#each listes[cle] as v (v)}<option value={v}>{v}</option>{/each}
			</select>
		{/each}
		<label class="case" class:actif={avecPack}><input type="checkbox" bind:checked={avecPack} /> Avec codes du pack</label>
		{#if avecFiltre}<button type="button" class="lien" onclick={() => ((filtres = { siqo: '', vignoble: '', couleur: '', type: '' }), (avecPack = false))}>Effacer les filtres</button>{/if}
	</div>
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	<div class="defile">
		<table>
			<thead><tr>{#each COLONNES as [, nom] (nom)}<th scope="col">{nom}</th>{/each}</tr></thead>
			<tbody>
				{#each lignes as l (l.code_inao)}
					<tr>{#each COLONNES as [cle] (cle)}<td>{l[cle] ?? ''}</td>{/each}</tr>
				{/each}
			</tbody>
		</table>
	</div>
	{#if total > lignes.length}<p class="doux">{lignes.length} premières lignes affichées.</p>{/if}
</section>

<style>
	.filtres {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.5rem;
	}
	.filtres select {
		flex: 0 1 11rem;
		width: auto;
		padding: 0.45rem 0.6rem;
		color: var(--texte-doux);
	}
	.filtres select.actif {
		color: var(--petrole);
		border-color: var(--citron);
		background: var(--accent-clair);
	}
	.case {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		margin: 0;
		font-weight: 500;
		font-size: 0.9rem;
		color: var(--texte-doux);
	}
	.case.actif {
		color: var(--petrole);
	}
	.vue {
		flex: 999 1 420px;
		min-width: 0;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 0.75rem;
	}
	.tete {
		display: flex;
		justify-content: space-between;
		align-items: baseline;
		gap: 0.5rem;
	}
	h2 {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.4rem;
	}
	.doux {
		color: var(--texte-doux);
		font-size: 0.85rem;
		margin: 0;
	}
	.defile {
		position: relative;
		overflow-x: auto;
	}
	table {
		width: 100%;
		border-collapse: collapse;
		font-size: 0.88rem;
	}
	th,
	td {
		text-align: left;
		padding: 0.45rem 0.5rem;
		border-bottom: 1px solid var(--bord);
		white-space: nowrap;
	}
	th {
		color: var(--texte-doux);
		font-size: 0.8rem;
	}
</style>
