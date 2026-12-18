<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import ChampFiche from '#lib/ChampFiche.svelte';

	/**
	 * Onglet Douanes (pack viticole) : un cadre par n° d'accise, avec ce que c'est, son adresse,
	 * ses habilitations (catégories de produits) et, en retrait, ses sous-entrepôts.
	 * Le premier cadre reprend le n° d'accise de la fiche (le numéro reste enregistré dans la fiche).
	 * @type {{ entreprise: any, champAccise: any | null, valeurAccise: any, onsaveAccise: (v: any) => void }}
	 */
	let { entreprise, champAccise, valeurAccise, onsaveAccise } = $props();

	/** Catégories de produits soumis à accise (codes EMCS) */
	const CATEGORIES = [
		['W200', 'Vins tranquilles'],
		['W300', 'Vins mousseux'],
		['I000', 'Produits intermédiaires'],
		['S200', 'Boissons spiritueuses'],
		['S300', 'Alcool éthylique']
	];
	const libelleCategorie = (/** @type {string} */ code) => CATEGORIES.find(([c]) => c === code)?.[1] ?? '';

	/** @type {any[]} */
	let lignes = $state([]);
	let disponible = $state(true);
	let erreur = $state('');
	/** @type {string | null} cadre dont on ajoute une habilitation libre */
	let autre = $state(null);
	let autreTexte = $state('');

	const COLONNES = 'id, type, parent_id, principal, accise, libelle, adresse, habilitations, ordre, created_at';
	$effect(() => {
		const id = entreprise.id;
		supabase
			.from('entrepots')
			.select(COLONNES)
			.eq('entreprise_id', id)
			.is('deleted_at', null)
			.order('ordre')
			.order('created_at')
			.then(({ data, error }) => {
				if (error) disponible = false;
				else lignes = data ?? [];
			});
	});

	const principal = $derived(lignes.find((x) => x.principal) ?? null);
	const autresAccises = $derived(lignes.filter((x) => x.type === 'accise' && !x.principal));
	const sousDe = (/** @type {string | null} */ id) => lignes.filter((x) => x.type === 'sous_entrepot' && x.parent_id === id);

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}
	/** @param {Record<string, any>} valeurs */
	async function inserer(valeurs) {
		const { data, error } = await supabase
			.from('entrepots')
			.insert({ espace_id: entreprise.espace_id, entreprise_id: entreprise.id, ordre: lignes.length, ...valeurs })
			.select(COLONNES)
			.single();
		if (error) throw error;
		lignes = [...lignes, data];
		return data;
	}
	/** Le cadre principal n'existe en base qu'à la première saisie */
	async function cadrePrincipal() {
		return principal ?? (await inserer({ type: 'accise', principal: true, ordre: 0 }));
	}

	/** @param {any} x @param {string} champ @param {any} v */
	function maj(x, champ, v) {
		const valeur = typeof v === 'string' ? v.trim() || null : v;
		if (JSON.stringify(x?.[champ] ?? null) === JSON.stringify(valeur)) return;
		agir(async () => {
			const cible = x ?? (await cadrePrincipal());
			const { error } = await supabase.from('entrepots').update({ [champ]: valeur }).eq('id', cible.id);
			if (error) throw error;
			cible[champ] = valeur;
		});
	}
	/** @param {any} cadre @param {string} code */
	function basculer(cadre, code) {
		const h = cadre?.habilitations ?? [];
		maj(cadre, 'habilitations', h.includes(code) ? h.filter((/** @type {string} */ c) => c !== code) : [...h, code]);
	}
	/** @param {any} cadre */
	function ajouterAutre(cadre) {
		const t = autreTexte.trim();
		autre = null;
		autreTexte = '';
		if (t && !(cadre?.habilitations ?? []).includes(t)) maj(cadre, 'habilitations', [...(cadre?.habilitations ?? []), t]);
	}
	/** @param {any} cadre */
	function ajouterSous(cadre) {
		agir(async () => {
			const parent = cadre ?? (await cadrePrincipal());
			await inserer({ type: 'sous_entrepot', parent_id: parent.id });
		});
	}
	/** @param {any} x */
	async function supprimer(x) {
		const quoi = x.type === 'accise' ? `le n° d'accise ${x.accise ?? ''} et ses sous-entrepôts` : `le sous-entrepôt ${x.accise ?? ''}`;
		if (!(await confirmer(`Supprimer ${quoi} ? Ils partent dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			const ids = [x.id, ...sousDe(x.id).map((s) => s.id)];
			const { error } = await supabase.from('entrepots').update({ deleted_at: new Date().toISOString() }).in('id', ids);
			if (error) throw error;
			lignes = lignes.filter((y) => !ids.includes(y.id));
		});
	}
</script>

{#snippet cadre(/** @type {any} */ x, /** @type {boolean} */ estPrincipal, /** @type {number} */ n)}
	<section class="carte cadre">
		<div class="tete">
			<h2>{estPrincipal ? "N° d'accise principal" : `N° d'accise ${n}`}</h2>
			{#if !estPrincipal}
				<button type="button" class="icone" aria-label="Supprimer ce n° d'accise" title="Supprimer" onclick={() => supprimer(x)}>
					<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
				</button>
			{/if}
		</div>
		<div class="grille">
			{#if estPrincipal}
				{#if champAccise}
					<ChampFiche champ={champAccise} valeur={valeurAccise} onsave={onsaveAccise} />
				{/if}
			{:else}
				<ChampFiche champ={{ id: `acc-${x.id}`, nom: "N° d'accise", type: 'texte' }} valeur={x.accise} onsave={(v) => maj(x, 'accise', v)} />
			{/if}
			<ChampFiche champ={{ id: `lib-${x?.id ?? 'p'}`, nom: "Ce que c'est", type: 'texte' }} valeur={x?.libelle ?? null} onsave={(v) => maj(x, 'libelle', v)} />
			<div class="large"><ChampFiche champ={{ id: `adr-${x?.id ?? 'p'}`, nom: 'Adresse', type: 'texte' }} valeur={x?.adresse ?? null} onsave={(v) => maj(x, 'adresse', v)} /></div>
		</div>

		<div class="habilitations">
			<span class="libelle">Habilitations</span>
			<div class="pastilles">
				{#each CATEGORIES as [code, nom] (code)}
					{@const actif = (x?.habilitations ?? []).includes(code)}
					<button type="button" class="pastille" class:actif aria-pressed={actif} title={nom} onclick={() => basculer(x, code)}>{code} · {nom}</button>
				{/each}
				{#each (x?.habilitations ?? []).filter((/** @type {string} */ c) => !libelleCategorie(c)) as c (c)}
					<button type="button" class="pastille actif" aria-pressed="true" onclick={() => basculer(x, c)}>{c} ×</button>
				{/each}
				{#if autre === (x?.id ?? 'p')}
					<form class="autre" onsubmit={(e) => (e.preventDefault(), ajouterAutre(x))}>
						<label for="aut-{x?.id ?? 'p'}" class="visuellement-cache">Autre habilitation</label>
						<!-- svelte-ignore a11y_autofocus -->
						<input id="aut-{x?.id ?? 'p'}" bind:value={autreTexte} placeholder="Code et nom" autofocus />
						<button type="submit" class="lien">OK</button>
					</form>
				{:else}
					<button type="button" class="pastille ajout" onclick={() => ((autre = x?.id ?? 'p'), (autreTexte = ''))}>+ Autre</button>
				{/if}
			</div>
		</div>

		<div class="sous">
			{#each sousDe(x?.id ?? null) as s, i (s.id)}
				<div class="sous-entrepot">
					<div class="grille">
						<ChampFiche champ={{ id: `sa-${s.id}`, nom: `Sous-entrepôt ${i + 1} : n° d'accise`, type: 'texte' }} valeur={s.accise} onsave={(v) => maj(s, 'accise', v)} />
						<ChampFiche champ={{ id: `sl-${s.id}`, nom: "Ce que c'est", type: 'texte' }} valeur={s.libelle} onsave={(v) => maj(s, 'libelle', v)} />
						<div class="large"><ChampFiche champ={{ id: `sd-${s.id}`, nom: 'Adresse', type: 'texte' }} valeur={s.adresse} onsave={(v) => maj(s, 'adresse', v)} /></div>
					</div>
					<button type="button" class="icone" aria-label="Supprimer ce sous-entrepôt" title="Supprimer" onclick={() => supprimer(s)}>
						<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
					</button>
				</div>
			{/each}
			<button type="button" class="ajout-ligne" onclick={() => ajouterSous(x)}>+ Sous-entrepôt</button>
		</div>
	</section>
{/snippet}

{#if !disponible}
	<p class="message erreur">Douanes : la base n'est pas encore à jour (migrations 51 et 52 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	<div class="douanes">
		{@render cadre(principal, true, 1)}
		{#each autresAccises as x, i (x.id)}
			{@render cadre(x, false, i + 2)}
		{/each}
		<button type="button" class="ajout-accise" onclick={() => agir(() => inserer({ type: 'accise' }))}>+ N° d'accise</button>
	</div>
{/if}

<style>
	.douanes {
		display: flex;
		flex-direction: column;
		gap: 1rem;
	}
	.cadre {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-left: 4px solid var(--citron);
		border-radius: var(--rayon);
		padding: 1.1rem 1.25rem;
	}
	.tete {
		display: flex;
		align-items: center;
		justify-content: space-between;
		margin-bottom: 0.75rem;
	}
	.tete h2 {
		margin: 0;
		font-size: 1rem;
	}
	.grille {
		flex: 1;
		min-width: 0;
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 14rem), 1fr));
		gap: 0.6rem 1rem;
	}
	.large {
		grid-column: 1 / -1;
	}
	.habilitations {
		margin-top: 0.9rem;
	}
	.libelle {
		display: block;
		font-weight: 600;
		font-size: 0.9rem;
		margin-bottom: 0.4rem;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
		align-items: center;
	}
	.pastille {
		font: inherit;
		font-size: 0.82rem;
		padding: 0.25rem 0.7rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--texte-doux);
		cursor: pointer;
	}
	.pastille.actif {
		background: var(--accent-clair);
		border-color: var(--citron);
		color: var(--petrole);
		font-weight: 600;
	}
	.pastille.ajout {
		border-style: dashed;
		color: var(--petrole);
	}
	.autre {
		display: inline-flex;
		gap: 0.4rem;
		align-items: center;
	}
	.autre input {
		width: 11rem;
		padding: 0.3rem 0.5rem;
		font-size: 0.85rem;
	}
	.sous {
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
		margin-top: 1rem;
	}
	.sous-entrepot {
		display: flex;
		align-items: flex-start;
		gap: 0.4rem;
		margin-left: 0.6rem;
		padding-left: 0.9rem;
		border-left: 3px solid var(--accent-clair);
	}
	.icone {
		flex: none;
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.sous-entrepot .icone {
		margin-top: 1.9rem;
	}
	.ajout-ligne,
	.ajout-accise {
		align-self: flex-start;
		font: inherit;
		font-size: 0.85rem;
		padding: 0.3rem 0.8rem;
		border-radius: 999px;
		border: 1px dashed var(--bord);
		background: none;
		color: var(--petrole);
		cursor: pointer;
	}
	.ajout-ligne {
		margin-left: 0.6rem;
	}
</style>
