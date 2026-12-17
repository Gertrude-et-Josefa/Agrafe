<script>
	import { analyserDeclaration, analyserCsv, motsPdf, motsImages } from '#lib/declarationRecolte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import RechercheReferentiel from '#lib/RechercheReferentiel.svelte';
	import { lignesParCode, proches, ressemblance, codeNormal, lienContact } from '#lib/referentielProduits.js';

	/**
	 * Chargement d'une déclaration de récolte : lecture, relecture, puis import validé.
	 * Chaque ligne est rattachée au référentiel par son code ; si le libellé lu ne correspond pas,
	 * le produit le plus proche est proposé, sinon on peut prévenir Gertrude & Josefa.
	 * @type {{ produitsExistants: any[], espaceId: string, entrepriseNom?: string,
	 *   onimport: (millesime: number, lignes: any[], numero: string, aRetirer: any[]) => Promise<void>, onfermer: () => void }}
	 */
	let { produitsExistants, espaceId, entrepriseNom = '', onimport, onfermer } = $props();
	const SEUIL = 0.6;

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
				return { ...p, ref: null, code_inao: null, statut: 'attente', proposition: null, garder: false };
			});
			await rattacher(lignes);
			for (const l of lignes) {
				const ex = existant(l, m);
				// nouveau : coché s'il reste du vin en cave particulière ; existant : coché s'il a changé
				l.garder = ex ? differences(l, ex).length > 0 : enCave(l);
			}
			retraits = {};
			etat = 'relecture';
		} catch (err) {
			erreur = err instanceof Error && /^Aucun produit/.test(err.message) ? err.message : messageErreur(err);
			etat = 'choix';
		}
	}

	/** Rattachement au référentiel : code trouvé et libellé ressemblant, sinon proposition du plus proche
	 * @param {any[]} ls */
	async function rattacher(ls) {
		let refs = new Map();
		try {
			refs = await lignesParCode(espaceId, ls.map((l) => l.code));
		} catch {
			for (const l of ls) l.statut = 'indisponible';
			return;
		}
		for (const l of ls) {
			const ref = refs.get(codeNormal(l.code)) ?? null;
			l.ref = null;
			l.code_inao = null;
			l.proposition = null;
			if (ref && (!l.nom?.trim() || ressemblance(l.nom, ref.libelle) >= SEUIL)) {
				l.ref = ref;
				l.code_inao = ref.code_inao;
				l.statut = 'ok';
				continue;
			}
			/** @type {any[]} */
			let candidats = ref ? [{ ...ref, score: ressemblance(l.nom, ref.libelle) }] : [];
			try {
				if (l.nom?.trim()) candidats = [...candidats, ...(await proches(espaceId, l.nom, 3))];
			} catch {
				// on garde ce qu'on a
			}
			candidats.sort((a, b) => Number(b.score ?? 0) - Number(a.score ?? 0));
			// le code de la déclaration fait foi tant qu'un autre produit ne ressemble pas nettement plus
			const parCode = ref ? candidats.find((c) => c.code_inao === ref.code_inao) : null;
			l.proposition = parCode && Number(candidats[0]?.score ?? 0) - Number(parCode.score) < 0.3 ? parCode : (candidats[0] ?? null);
			l.statut = l.proposition ? 'proposition' : 'introuvable';
		}
	}
	/** @param {any} l */
	function accepter(l) {
		l.ref = l.proposition;
		l.code_inao = l.proposition.code_inao;
		l.statut = 'ok';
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
		if (l.code_inao && (ex.code_inao ?? '') !== l.code_inao) d.push('Référentiel');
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
	const aRelire = (/** @type {any} */ l) => l.statut !== 'ok';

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
						<th scope="col">Référentiel</th>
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
							<td><input class="code" aria-label="Code produit" bind:value={l.code} onchange={() => rattacher([l])} /></td>
							<td>
								<input class="nom" aria-label="Nom du produit {l.code}" bind:value={l.nom} />
								<span class="etat">{comparaison(l)}</span>
							</td>
							<td class="ref">
								{#if l.statut === 'ok'}
									<span>{l.ref?.libelle}</span>{#if l.ref?.code_inao !== codeNormal(l.code)} <span class="doux">{l.ref?.code_inao}</span>{/if}
								{:else if l.statut === 'proposition'}
									<span>Le plus proche : <strong>{l.proposition.libelle}</strong> <span class="doux">{l.proposition.code_inao}</span></span>
									<span class="choix-ref">
										<button type="button" class="lien" onclick={() => accepter(l)}>Oui</button>
										<button type="button" class="lien" onclick={() => (l.statut = 'introuvable')}>Non</button>
									</span>
								{:else if l.statut === 'introuvable'}
									<span class="manquant">Introuvable</span>
									<button type="button" class="lien" onclick={() => (l.choisir = !l.choisir)}>Choisir dans le référentiel</button>
									<a class="lien" href={lienContact({ code: l.code, libelle: l.nom, entreprise: entrepriseNom })}>Contacter Gertrude & Josefa</a>
								{:else if l.statut === 'indisponible'}
									<span class="doux">Référentiel indisponible</span>
								{/if}
							</td>
							<td><input class="mention" aria-label="Mention de {l.code}" bind:value={l.mention} /></td>
							{#each /** @type {const} */ (['particuliere', 'vinification', 'revendicable']) as cle (cle)}
								<td><input class="nombre" inputmode="decimal" aria-label="{cle} {l.code}" value={champ(l[cle])} onchange={(ev) => (l[cle] = nombre(ev.currentTarget.value))} /></td>
							{/each}
						</tr>
						{#if l.choisir}
							<tr class="ligne-choix">
								<td></td>
								<td colspan="7">
									<RechercheReferentiel
										id="ref-{i}"
										{espaceId}
										onchoisir={(r) => ((l.ref = r), (l.code_inao = r.code_inao), (l.statut = 'ok'), (l.choisir = false))}
										onannuler={() => (l.choisir = false)}
									/>
								</td>
							</tr>
						{/if}
					{/each}
				</tbody>
				<tfoot>
					<tr class="total">
						<td></td>
						<th scope="row" colspan="4">Total des produits cochés</th>
						{#each /** @type {const} */ (['particuliere', 'vinification', 'revendicable']) as cle (cle)}
							{@const t = lignes.filter((l) => l.garder).reduce((s, l) => s + (Number(l[cle]) || 0), 0)}
							<td class="nb">{t ? t.toLocaleString('fr-FR', { maximumFractionDigits: 2 }) : ''}</td>
						{/each}
					</tr>
				</tfoot>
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
	td input:not([type='checkbox']) {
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
	.ref {
		min-width: 14rem;
		max-width: 22rem;
		font-size: 0.88rem;
	}
	.ref > * {
		margin-right: 0.4rem;
	}
	.choix-ref {
		display: inline-flex;
		gap: 0.75rem;
	}
	.manquant {
		padding: 0.1rem 0.45rem;
		border-radius: 999px;
		background: var(--erreur-fond);
		color: var(--erreur);
		font-size: 0.75rem;
		font-weight: 600;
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
	.relire .ref {
		box-shadow: inset 3px 0 0 var(--erreur);
	}
	.total th,
	.total td {
		padding-top: 0.7rem;
		border-top: 2px solid var(--bord);
		font-weight: 700;
		color: var(--petrole);
	}
	.total th {
		text-align: right;
		padding-right: 0.75rem;
	}
	.total .nb {
		text-align: right;
		padding-right: 0.75rem;
		font-variant-numeric: tabular-nums;
	}
	.ligne-choix td {
		padding: 0.5rem 0.4rem 1rem;
		background: var(--accent-clair);
	}
</style>
