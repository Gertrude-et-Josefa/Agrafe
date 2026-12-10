<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { base, ongletsActifs, colonnesDe, chargerLignes, lireCSV, creerColonne, completerOptions, importerLignes, ligneParNom, texteCellule } from '#lib/base.svelte.js';

	/** @type {{ ongletId: string, onfermer: () => void }} */
	let { ongletId, onfermer } = $props();

	// svelte-ignore state_referenced_locally
	let cible = $state(ongletId);
	let nomFichier = $state('');
	/** @type {string[]} */
	let entetes = $state([]);
	/** @type {string[][]} */
	let donnees = $state([]);
	/** correspondance : index de colonne du fichier → id de colonne Agrafe, '' (ignorer) ou 'nouvelle' @type {string[]} */
	let correspondance = $state([]);
	let erreur = $state('');
	let envoi = $state(false);
	let progres = $state(0);

	const colonnes = $derived(colonnesDe(cible));
	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase().trim();

	/** @param {Event} e */
	async function lire(e) {
		const f = /** @type {HTMLInputElement} */ (e.currentTarget).files?.[0];
		if (!f) return;
		nomFichier = f.name;
		const lignes = lireCSV(await f.text());
		entetes = lignes[0] ?? [];
		donnees = lignes.slice(1);
		deviner();
		await chargerLignes(cible).catch(() => {});
	}

	// « Codes Douanes » ou « contenants » retrouvent « Code douane » et « Contenant »
	const forme = (/** @type {string} */ s) =>
		sansAccent(s)
			.split(/[\s_-]+/)
			.map((m) => m.replace(/s$/, ''))
			.join(' ');
	function deviner() {
		correspondance = entetes.map((h) => colonnes.find((c) => forme(c.nom) === forme(h) || (c.cle && forme(c.cle) === forme(h)))?.id ?? '');
	}
	$effect(() => {
		void cible;
		if (entetes.length) deviner();
	});

	/** @param {number} i */
	const exemple = (i) => donnees.find((l) => l[i]?.trim())?.[i] ?? '';

	// Lignes prêtes (valeurs brutes par colonne Agrafe)
	const apercu = $derived.by(() => {
		const utiles = correspondance.map((c, i) => ({ c, i })).filter((x) => x.c && x.c !== 'nouvelle');
		return donnees.map((l) => Object.fromEntries(utiles.map(({ c, i }) => [c, (l[i] ?? '').trim()])));
	});
	const existantes = $derived(
		new Set((base.lignes[cible] ?? []).map((l) => colonnes.filter((c) => correspondance.includes(c.id)).map((c) => sansAccent(texteCellule(l, c))).join('|')))
	);
	const doublons = $derived(apercu.filter((v) => existantes.has(colonnes.filter((c) => correspondance.includes(c.id)).map((c) => sansAccent(v[c.id] ?? '')).join('|'))).length);
	const codesManquants = $derived(
		apercu.filter((v) => colonnes.some((c) => c.type === 'code' && correspondance.includes(c.id) && !v[c.id])).length
	);

	async function importer() {
		envoi = true;
		erreur = '';
		try {
			// Nouvelles colonnes demandées
			const map = [...correspondance];
			for (let i = 0; i < map.length; i++) {
				if (map[i] === 'nouvelle') {
					const c = await creerColonne(cible, { nom: entetes[i] || `Colonne ${i + 1}`, type: 'texte' });
					map[i] = c.id;
				}
			}
			const cols = colonnesDe(cible);
			const cache = new Map();
			/** @type {Record<string, any>[]} */
			const lignes = [];
			/** @type {Record<string, string[]>} */
			const options = {};
			for (const l of donnees) {
				/** @type {Record<string, any>} */
				const v = {};
				for (let i = 0; i < map.length; i++) {
					const id = map[i];
					const brut = (l[i] ?? '').trim();
					if (!id || !brut) continue;
					const c = cols.find((x) => x.id === id);
					if (!c) continue;
					if (c.type === 'lien' && c.onglet_lie_id) v[id] = await ligneParNom(c.onglet_lie_id, brut, cache);
					else if (c.type === 'nombre') {
						const n = Number(brut.replace(/\s/g, '').replace(',', '.'));
						if (!isNaN(n)) v[id] = n;
					} else {
						v[id] = brut;
						if (c.type === 'liste') (options[id] ??= []).push(brut);
					}
				}
				if (Object.keys(v).length) lignes.push(v);
			}
			for (const [id, vals] of Object.entries(options)) {
				const c = cols.find((x) => x.id === id);
				if (c) await completerOptions(c, vals);
			}
			await importerLignes(cible, lignes, (n) => (progres = n));
			onfermer();
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			envoi = false;
		}
	}
</script>

<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && !envoi && onfermer()}>
	<section class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-import">
		<h2 id="titre-import">Importer {nomFichier || 'un CSV'}</h2>

		<label for="imp-onglet">Onglet</label>
		<select id="imp-onglet" bind:value={cible}>
			{#each ongletsActifs() as o (o.id)}<option value={o.id}>{o.nom}</option>{/each}
		</select>

		{#if !entetes.length}
			<label for="imp-fichier">Fichier</label>
			<input id="imp-fichier" type="file" accept=".csv,text/csv,.txt" onchange={lire} />
		{:else}
			<div class="defile">
				<table>
					<thead><tr><th scope="col">Colonne du fichier</th><th scope="col" aria-hidden="true"></th><th scope="col">Champ Agrafe</th></tr></thead>
					<tbody>
						{#each entetes as h, i (i)}
							<tr>
								<th scope="row">{h || `Colonne ${i + 1}`}<small>{exemple(i)}</small></th>
								<td class="fleche" aria-hidden="true">→</td>
								<td>
									<select aria-label="Champ pour {h}" bind:value={correspondance[i]}>
										<option value="">Ne pas importer</option>
										{#each colonnes as c (c.id)}<option value={c.id}>{c.nom}</option>{/each}
										<option value="nouvelle">Nouvelle colonne</option>
									</select>
								</td>
							</tr>
						{/each}
					</tbody>
				</table>
			</div>
			<div class="bilan">
				<span class="badge ok">{donnees.length} {donnees.length > 1 ? 'lignes' : 'ligne'}</span>
				{#if doublons}<span class="badge moyen">{doublons} {doublons > 1 ? 'doublons' : 'doublon'}</span>{/if}
				{#if codesManquants}<span class="badge alerte">{codesManquants} {codesManquants > 1 ? 'codes manquants' : 'code manquant'}</span>{/if}
			</div>
		{/if}

		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		<div class="pied">
			<button class="bouton secondaire" onclick={onfermer} disabled={envoi}>Annuler</button>
			<button class="bouton" onclick={importer} disabled={envoi || !entetes.length || !correspondance.some(Boolean)}>{envoi ? `Import… ${progres}` : 'Importer'}</button>
		</div>
	</section>
</div>

<style>
	.fond {
		position: fixed;
		inset: 0;
		z-index: 40;
		display: grid;
		place-items: center;
		padding: 1rem;
		background: rgb(3 45 50 / 0.25);
	}
	.fenetre {
		width: 100%;
		max-width: 660px;
		max-height: calc(100vh - 2rem);
		overflow: auto;
		background: var(--carte);
		border-radius: var(--rayon);
		padding: 1.25rem;
		box-shadow: var(--ombre);
	}
	h2 {
		margin: 0 0 0.5rem;
		font-family: var(--police-titre);
	}
	.defile {
		position: relative;
		overflow-x: auto;
		margin-top: 1rem;
	}
	table {
		width: 100%;
		border-collapse: collapse;
	}
	th,
	td {
		text-align: left;
		padding: 0.5rem;
		border-bottom: 1px solid var(--bord);
	}
	thead th {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	tbody th small {
		display: block;
		font-weight: 400;
		color: var(--texte-doux);
		max-width: 16rem;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.fleche {
		color: var(--texte-doux);
	}
	.bilan {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		margin-top: 0.8rem;
	}
	.badge {
		padding: 0.25rem 0.7rem;
		border-radius: 999px;
		font-size: 0.85rem;
		font-weight: 600;
	}
	.ok {
		background: var(--accent-clair);
	}
	.moyen {
		background: var(--gris-bleute);
	}
	.alerte {
		background: var(--erreur-fond);
		color: var(--erreur);
	}
	.pied {
		display: flex;
		justify-content: flex-end;
		gap: 0.6rem;
		margin-top: 1rem;
	}
</style>
