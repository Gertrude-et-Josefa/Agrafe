<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { lireExcel } from '#lib/lireExcel.js';
	import ReferentielVue from './ReferentielVue.svelte';

	/**
	 * Référentiel viticole (administratrice) : consultation et mise à jour depuis le classeur Excel
	 * (feuille « BDD complète » + une feuille par pack, reliées par le code INAO).
	 */

	const GENERIQUES = ['code_inao', 'siqo', 'appellation', 'vignoble', 'libelle', 'couleur', 'cepage', 'type'];
	const PACK = ['code_negociant', 'nc8_moins_2l', 'nc8_2_10l', 'nc8_plus_10l', 'interpro_moins_2l', 'interpro_2_10l', 'interpro_plus_10l', 'categorie_accise'];
	const PAQUET = 1000;

	let etape = $state(/** @type {'repos' | 'lecture' | 'envoi' | 'apercu' | 'application' | 'fini'} */ ('repos'));
	let erreur = $state('');
	let progression = $state(0);
	let nomFichier = $state('');
	/** @type {any} */
	let apercu = $state(null);
	/** @type {string[]} */
	let refusees = $state([]);
	/** @type {any} */
	let resultat = $state(null);
	let version = $state(0);

	// Page réservée à l'administratrice : le message d'origine est affiché pour trouver la cause
	/** @param {any} e @param {string} etapeEnCours */
	function detail(e, etapeEnCours) {
		const brut = String(e?.message ?? e ?? '');
		const fr = messageErreur(e);
		return brut && !fr.includes(brut) ? `${fr} (${etapeEnCours} : ${[brut, e?.details, e?.hint, e?.code].filter(Boolean).join(' · ')})` : fr;
	}

	/** @param {string[][]} lignes */
	function enObjets(lignes) {
		const entetes = (lignes[0] ?? []).map((h) => String(h ?? '').trim());
		return lignes.slice(1).map((l) => Object.fromEntries(entetes.map((h, i) => [h, (l[i] ?? '').trim()])));
	}

	/** @param {File} fichier */
	async function charger(fichier) {
		erreur = '';
		apercu = null;
		resultat = null;
		refusees = [];
		nomFichier = fichier.name;
		try {
			etape = 'lecture';
			const feuilles = await lireExcel(fichier);
			const noms = Object.keys(feuilles);
			const nomBdd = noms.find((n) => n.toLowerCase().startsWith('bdd')) ?? noms[0];
			const bdd = enObjets(feuilles[nomBdd] ?? []);
			if (!bdd.length || !('code_inao' in bdd[0]) || !('libelle' in bdd[0])) throw new Error(`La feuille « ${nomBdd} » doit avoir les colonnes code_inao et libelle.`);
			/** @type {Map<string, Record<string, string>>} */
			const lignes = new Map();
			for (const r of bdd) {
				if (!r.code_inao) continue;
				lignes.set(r.code_inao, Object.fromEntries(GENERIQUES.map((c) => [c, r[c] ?? ''])));
			}
			// Feuilles de pack : détails ajoutés aux lignes de la BDD complète, jamais de ligne nouvelle
			for (const nom of noms) {
				if (nom === nomBdd) continue;
				const f = enObjets(feuilles[nom]);
				if (!f.length || !('code_inao' in f[0])) continue;
				for (const r of f) {
					if (!r.code_inao) continue;
					const l = lignes.get(r.code_inao);
					if (!l) {
						refusees = [...refusees, `${nom} : ${r.code_inao}`];
						continue;
					}
					for (const c of PACK) if (r[c]) l[c] = r[c];
				}
			}
			const tout = [...lignes.values()].map((l) => Object.fromEntries([...GENERIQUES, ...PACK].map((c) => [c, l[c] || null])));

			etape = 'envoi';
			for (let i = 0; i < tout.length; i += PAQUET) {
				const { error } = await supabase.rpc('charger_referentiel', { p_lignes: tout.slice(i, i + PAQUET), p_debut: i === 0 });
				if (error) throw error;
				progression = Math.round(((i + PAQUET) / tout.length) * 100);
			}
			const { data, error } = await supabase.rpc('apercu_referentiel');
			if (error) throw error;
			apercu = data;
			etape = 'apercu';
		} catch (e) {
			erreur = detail(e, etape === 'lecture' ? 'Lecture du fichier' : 'Envoi des lignes');
			etape = 'repos';
		}
	}

	async function appliquer() {
		erreur = '';
		etape = 'application';
		const { data, error } = await supabase.rpc('appliquer_referentiel');
		if (error) {
			erreur = detail(error, 'Application');
			etape = 'apercu';
			return;
		}
		resultat = { ...data, modifiees: apercu?.modifiees };
		etape = 'fini';
		version++;
	}

	async function annuler() {
		await supabase.rpc('annuler_import_referentiel');
		etape = 'repos';
		apercu = null;
	}

	const nombre = (/** @type {number} */ n) => (n ?? 0).toLocaleString('fr-FR');
</script>


<section class="carte maj">
	{#if etape === 'repos' || etape === 'fini'}
		<label class="bouton">
			<input type="file" class="visuellement-cache" accept=".xlsx" onchange={(e) => (e.currentTarget.files?.[0] && charger(e.currentTarget.files[0]), (e.currentTarget.value = ''))} />
			Mettre à jour depuis le fichier Excel
		</label>
		{#if resultat}
			<p class="message succes" role="status">
				Référentiel mis à jour : {nombre(resultat.ajoutees)} lignes ajoutées, {nombre(resultat.modifiees ?? 0)} modifiées.
			</p>
		{/if}
	{:else if etape === 'lecture'}
		<p>Lecture de {nomFichier}…</p>
	{:else if etape === 'envoi'}
		<p>Envoi : {Math.min(progression, 100)} %</p>
		<progress max="100" value={progression}></progress>
	{:else if etape === 'apercu' || etape === 'application'}
		<h2>{nomFichier}</h2>
		<dl class="resume">
			<div><dt>Lignes nouvelles</dt><dd>{nombre(apercu.nouvelles)}</dd></div>
			<div><dt>Lignes modifiées</dt><dd>{nombre(apercu.modifiees)}</dd></div>
			<div><dt>Absentes du fichier (gardées)</dt><dd>{nombre(apercu.absentes)}</dd></div>
			<div><dt>Refusées</dt><dd>{nombre(apercu.rejetees + refusees.length)}</dd></div>
		</dl>
		{#if apercu.exemples_modifiees?.length}
			<ul class="exemples">
				{#each apercu.exemples_modifiees as x (x.code_inao)}
					<li><code>{x.code_inao}</code> {x.avant} → {x.apres}</li>
				{/each}
			</ul>
		{/if}
		{#if refusees.length}
			<details>
				<summary>Codes de pack absents de la BDD complète ({refusees.length})</summary>
				<ul class="exemples">
					{#each refusees.slice(0, 100) as r (r)}<li>{r}</li>{/each}
				</ul>
			</details>
		{/if}
		<div class="pied">
			<button class="lien" onclick={annuler} disabled={etape === 'application'}>Annuler</button>
			<button class="bouton" onclick={appliquer} disabled={etape === 'application'}>{etape === 'application' ? 'Mise à jour…' : 'Appliquer'}</button>
		</div>
	{/if}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
</section>

{#key version}<ReferentielVue />{/key}

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		margin-bottom: 1.25rem;
	}
	.maj .bouton {
		display: inline-block;
		cursor: pointer;
	}
	h2 {
		margin: 0 0 0.75rem;
		font-size: 1.05rem;
	}
	progress {
		width: 100%;
	}
	.resume {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(10rem, 1fr));
		gap: 0.75rem;
		margin: 0;
	}
	.resume div {
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		padding: 0.6rem 0.8rem;
	}
	.resume dt {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.resume dd {
		margin: 0.2rem 0 0;
		font-size: 1.3rem;
		font-weight: 700;
	}
	.exemples {
		margin: 0.75rem 0 0;
		padding-left: 1.1rem;
		font-size: 0.9rem;
		color: var(--texte-doux);
	}
	details {
		margin-top: 0.75rem;
	}
	.pied {
		display: flex;
		justify-content: flex-end;
		align-items: center;
		gap: 1rem;
		margin-top: 1rem;
	}
	.message {
		margin: 0.75rem 0 0;
	}
</style>
