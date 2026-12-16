<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';

	/** Référentiel viticole, en lecture seule (administratrices). Les mises à jour se font dans Supabase. */
	let texte = $state('');
	/** @type {any[]} */
	let lignes = $state([]);
	let total = $state(0);
	let erreur = $state('');
	let minuteur = 0;

	$effect(() => {
		const q = texte.trim();
		clearTimeout(minuteur);
		minuteur = window.setTimeout(() => charger(q), 300);
		return () => clearTimeout(minuteur);
	});

	/** @param {string} q */
	async function charger(q) {
		let r = supabase.from('referentiel_viticole').select('*', { count: 'exact' }).order('appellation').order('code_inao').limit(200);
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
