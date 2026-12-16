<script>
	import { analyserDeclaration, analyserCsv, motsPdf, motsImages } from '#lib/declarationRecolte.js';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Chargement d'une déclaration de récolte : lecture, relecture, puis import validé.
	 * @type {{ produitsExistants: any[], appellationDuCode: (code: string) => string, listeAppellations: { id: string, libelle: string }[],
	 *   onimport: (millesime: number, lignes: any[], numero: string, aRetirer: any[]) => Promise<void>, onfermer: () => void }}
	 */
	let { produitsExistants, appellationDuCode, listeAppellations, onimport, onfermer } = $props();

	let etat = $state(/** @type {'choix' | 'lecture' | 'relecture'} */ ('choix'));
	let progres = $state(0);
	let erreur = $state('');
	let envoi = $state(false);
	/** @type {{ millesime: number | null, cvi: string, siret: string, raison: string, numero: string } | null} */
	let entete = $state(null);
	let millesime = $state('');
	/** @type {any[]} */
	let lignes = $state([]);

	/** @param {Event} e */
	async function lire(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const fichiers = [...(input.files ?? [])];
		input.value = '';
		if (!fichiers.length) return;
		erreur = '';
		etat = 'lecture';
		progres = 0;
		try {
			const pdfs = fichiers.filter((f) => /pdf$/i.test(f.type) || /\.pdf$/i.test(f.name));
			const images = fichiers.filter((f) => f.type.startsWith('image/'));
			const csv = fichiers.filter((f) => /\.(csv|txt)$/i.test(f.name) || f.type === 'text/csv');
			let r;
			if (csv.length) r = analyserCsv(await csv[0].text());
			else {
				const pages = [];
				for (const f of pdfs) pages.push(...(await motsPdf(f)));
				if (images.length) pages.push(...(await motsImages(images, (p) => (progres = p))));
				r = analyserDeclaration(pages);
			}
			if (!r.produits.length) throw new Error("Aucun produit trouvé dans ce fichier. Essayez le PDF téléchargé sur le site des douanes.");
			entete = r;
			millesime = String(r.millesime ?? new Date().getFullYear());
			const m = Number(millesime);
			lignes = r.produits.map((p) => {
				const l = { ...p, appellation_id: appellationDuCode(p.code), garder: false };
				const ex = existant(l, m);
				// nouveau : coché s'il reste du vin en cave particulière ; existant : coché s'il a changé
				l.garder = ex ? differences(l, ex).length > 0 : enCave(l);
				return l;
			});
			retraits = {};
			etat = 'relecture';
		} catch (err) {
			erreur = err instanceof Error && /^Aucun produit/.test(err.message) ? err.message : messageErreur(err);
			etat = 'choix';
		}
	}

	/** @type {Record<string, boolean>} produits existants absents du fichier, à mettre à la corbeille */
	let retraits = $state({});
	const CHAMPS = /** @type {const} */ ([
		['particuliere', 'cave_particuliere_hl', 'Cave particulière'],
		['vinification', 'vinification_hl', 'Vinification'],
		['revendicable', 'revendicable_hl', 'Revendicable']
	]);
	/** @param {any} l @param {number} [m] */
	const existant = (l, m = Number(millesime)) => produitsExistants.find((p) => p.millesime === m && p.code_produit === l.code.trim().toUpperCase());
	/** @param {any} l */
	const enCave = (l) => (l.particuliere ?? 0) > 0 || (l.revendicable ?? 0) > 0 || (l.vinification ?? 0) > 0;
	/** Écarts entre la ligne lue et le produit déjà enregistré @param {any} l @param {any} ex */
	function differences(l, ex) {
		/** @type {string[]} */
		const d = [];
		for (const [cle, col, nom] of CHAMPS) {
			const a = ex[col] === null || ex[col] === undefined ? null : Number(ex[col]);
			if (a !== l[cle]) d.push(`${nom} ${a ?? '–'} → ${l[cle] ?? '–'}`);
		}
		if ((ex.nom ?? '') !== (l.nom ?? '')) d.push('Nom');
		if ((ex.mention ?? '') !== (l.mention ?? '')) d.push(`Mention ${ex.mention || '–'} → ${l.mention || '–'}`);
		if ((ex.appellation_id ?? '') !== (l.appellation_id ?? '')) d.push('Appellation');
		return d;
	}
	/** @param {any} l */
	function comparaison(l) {
		const ex = existant(l);
		if (!ex) return enCave(l) ? 'Nouveau' : 'Nouveau, hors cave particulière';
		const d = differences(l, ex);
		return d.length ? d.join(' · ') : 'Identique';
	}
	const absents = $derived(produitsExistants.filter((p) => p.millesime === Number(millesime) && !lignes.some((l) => l.code.trim().toUpperCase() === p.code_produit)));
	const choisies = $derived(lignes.filter((l) => l.garder));
	const aRetirer = $derived(absents.filter((p) => retraits[p.id]));
	const aRelire = (/** @type {any} */ l) => !l.appellation_id;

	/** Nombre affiché et modifiable (virgule) @param {number | null} v */
	const champ = (v) => (v === null || v === undefined ? '' : String(v).replace('.', ','));
	/** @param {string} s */
	const nombre = (s) => {
		const t = s.replace(/\s/g, '').replace(',', '.');
		return t === '' || !Number.isFinite(Number(t)) ? null : Number(t);
	};

	async function importer() {
		const m = Number(millesime);
		if ((!choisies.length && !aRetirer.length) || !(m > 1900) || envoi) return;
		envoi = true;
		erreur = '';
		try {
			await onimport(m, choisies, entete?.numero ?? '', aRetirer);
			onfermer();
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			envoi = false;
		}
	}
</script>

<section class="carte chargement" aria-label="Déclaration de récolte">
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if etat === 'choix'}
		<div class="choix">
			<label class="bouton">
				Choisir le fichier
				<input type="file" class="visuellement-cache" accept=".pdf,.csv,.png,.jpg,.jpeg,application/pdf,text/csv,image/png,image/jpeg" multiple onchange={lire} />
			</label>
			<span class="doux">PDF, CSV, PNG ou JPG</span>
			<span class="espace"></span>
			<button type="button" class="lien" onclick={onfermer}>Annuler</button>
		</div>
	{:else if etat === 'lecture'}
		<p class="doux" role="status">Lecture de la déclaration…{#if progres > 0} {Math.round(progres * 100)} %{/if}</p>
	{:else}
		<div class="entete">
			<div>
				<strong>{entete?.raison || 'Déclaration de récolte'}</strong>
				<span class="doux">{[entete?.cvi && `CVI ${entete.cvi}`, entete?.numero && `n° ${entete.numero}`].filter(Boolean).join(' · ')}</span>
			</div>
			<div class="mil">
				<label for="dr-mil">Millésime</label>
				<input id="dr-mil" class="court" inputmode="numeric" bind:value={millesime} />
			</div>
		</div>

		<div class="defile">
			<table>
				<thead>
					<tr>
						<th scope="col"><span class="visuellement-cache">Importer</span></th>
						<th scope="col">Code</th>
						<th scope="col">Produit</th>
						<th scope="col">Appellation</th>
						<th scope="col">Mention</th>
						<th scope="col">Cave particulière (hl)</th>
						<th scope="col">Vinification (hl)</th>
						<th scope="col">Revendicable (hl)</th>
					</tr>
				</thead>
				<tbody>
					{#each lignes as l, i (i)}
						<tr class:ecarte={!l.garder} class:relire={l.garder && aRelire(l)}>
							<td><input type="checkbox" aria-label="Importer {l.code}" bind:checked={l.garder} /></td>
							<td><input class="code" aria-label="Code produit" bind:value={l.code} /></td>
							<td>
								<input class="nom" aria-label="Nom du produit {l.code}" bind:value={l.nom} />
								<span class="etat">{comparaison(l)}</span>
							</td>
							<td>
								<select aria-label="Appellation de {l.code}" bind:value={l.appellation_id}>
									<option value="">À choisir</option>
									{#each listeAppellations as a (a.id)}<option value={a.id}>{a.libelle}</option>{/each}
								</select>
							</td>
							<td><input class="mention" aria-label="Mention de {l.code}" bind:value={l.mention} /></td>
							{#each /** @type {const} */ (['particuliere', 'vinification', 'revendicable']) as cle (cle)}
								<td><input class="nombre" inputmode="decimal" aria-label="{cle} {l.code}" value={champ(l[cle])} onchange={(ev) => (l[cle] = nombre(ev.currentTarget.value))} /></td>
							{/each}
						</tr>
					{/each}
				</tbody>
			</table>
		</div>

		{#if absents.length}
			<div class="absents">
				<span class="titre-absents">Déjà enregistrés, absents du fichier</span>
				{#each absents as p (p.id)}
					<label class="case"><input type="checkbox" bind:checked={retraits[p.id]} /> Mettre à la corbeille {p.code_produit}{p.nom ? ` · ${p.nom}` : ''}</label>
				{/each}
			</div>
		{/if}

		<div class="actions">
			<button type="button" class="lien" onclick={() => ((etat = 'choix'), (lignes = []))}>Autre fichier</button>
			<span class="espace"></span>
			<button type="button" class="lien" onclick={onfermer}>Annuler</button>
			<button type="button" class="bouton" disabled={(!choisies.length && !aRetirer.length) || envoi} onclick={importer}>Valider{choisies.length ? ` ${choisies.length} produit${choisies.length > 1 ? 's' : ''}` : ''}</button>
		</div>
	{/if}
</section>

<style>
	.chargement {
		padding: 1rem 1.25rem;
	}
	.choix,
	.actions,
	.entete {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.75rem;
	}
	.entete {
		justify-content: space-between;
		margin-bottom: 0.75rem;
	}
	.entete > div:first-child {
		display: flex;
		flex-direction: column;
	}
	.mil {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}
	.mil label {
		margin: 0;
	}
	.court {
		width: 5.5rem;
	}
	.actions {
		margin-top: 1rem;
	}
	.espace {
		flex: 1;
	}
	.doux {
		color: var(--texte-doux);
	}
	.defile {
		position: relative;
		overflow-x: auto;
	}
	table {
		border-collapse: collapse;
		min-width: 100%;
	}
	th,
	td {
		text-align: left;
		padding: 0.35rem 0.3rem;
		border-bottom: 1px solid var(--bord);
		vertical-align: middle;
	}
	thead th {
		font-size: 0.8rem;
		color: var(--texte-doux);
		white-space: nowrap;
	}
	td input:not([type='checkbox']),
	td select {
		padding: 0.35rem 0.45rem;
		font-size: 0.9rem;
	}
	td input[type='checkbox'] {
		width: 1.1rem;
		height: 1.1rem;
	}
	.code {
		width: 6.5rem;
	}
	.nom {
		width: 15rem;
	}
	.mention {
		width: 4.5rem;
	}
	.nombre {
		width: 5.5rem;
		text-align: right;
	}
	td select {
		width: 11rem;
	}
	.etat {
		display: block;
		margin-top: 0.2rem;
		font-size: 0.78rem;
		color: var(--texte-doux);
	}
	.absents {
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
		margin-top: 1rem;
	}
	.titre-absents {
		font-weight: 600;
	}
	.case {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		margin: 0;
		font-weight: 400;
	}
	.case input {
		width: 1.1rem;
		height: 1.1rem;
	}
	.ecarte {
		opacity: 0.45;
	}
	.relire td:nth-child(4) select {
		border-color: var(--erreur);
	}
</style>
