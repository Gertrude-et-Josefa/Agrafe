<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import RechercheReferentiel from '#lib/RechercheReferentiel.svelte';
	import { lignesParCode, codeNormal } from '#lib/referentielProduits.js';
	import { supabase } from '#lib/supabase.js';
	import { labels, chargerLabels, nomLabel } from '#lib/labels.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import ChargementDeclaration from './ChargementDeclaration.svelte';

	/** @type {{ entreprise: any }} */
	let { entreprise } = $props();

	let erreur = $state('');
	let disponible = $state(true);
	/** @type {any[]} */
	let produits = $state([]);
	/** @type {any[]} */
	let cuvees = $state([]);
	/** @type {number | null} */
	let millesimeVu = $state(null);
	let chargement = $state(false);
	/** @type {any | null} produit en cours de saisie */
	let editionProduit = $state(null);
	/** @type {any | null} cuvée en cours de saisie */
	let editionCuvee = $state(null);

	/** @type {Map<string, any>} lignes du référentiel par code INAO */
	let refs = $state(new Map());
	const CONTENANTS = /** @type {const} */ ([
		['Moins de 2 L', 'nc8_moins_2l'],
		['2 à 10 L', 'nc8_2_10l'],
		['Plus de 10 L', 'nc8_plus_10l']
	]);
	const CONTENANCES = [18.7, 25, 37.5, 50, 75, 100, 150, 300, 500, 1000, 2000];

	$effect(() => {
		const id = entreprise.id;
		Promise.all([
			supabase.from('produits').select('*').eq('entreprise_id', id).is('deleted_at', null),
			supabase.from('cuvees').select('*').eq('entreprise_id', id).is('deleted_at', null).order('nom')
		]).then(([p, c]) => {
			if (p.error) {
				disponible = false;
				erreur = "Produits : la base n'est pas encore à jour (migration 33 à passer dans Supabase).";
			} else {
				produits = p.data ?? [];
				chargerRefs();
			}
			if (c.error) erreur = messageErreur(c.error);
			else cuvees = c.data ?? [];
		});
	});
	$effect(() => {
		chargerLabels();
	});
	/** Lignes du référentiel des produits ; un produit pas encore rattaché l'est d'après son code */
	async function chargerRefs() {
		try {
			const m = await lignesParCode(entreprise.espace_id, produits.map((p) => p.code_inao ?? p.code_produit));
			refs = m;
			for (const p of produits.filter((x) => !x.code_inao && m.has(codeNormal(x.code_produit)))) {
				const { error } = await supabase.from('produits').update({ code_inao: codeNormal(p.code_produit) }).eq('id', p.id);
				if (!error) p.code_inao = codeNormal(p.code_produit);
			}
		} catch {
			// référentiel pas encore à jour (migration 47) : les produits restent affichés tels quels
		}
	}
	/** @param {any} p */
	const refDe = (p) => (p?.code_inao ? (refs.get(p.code_inao) ?? null) : null);

	const millesimes = $derived([...new Set(produits.map((p) => p.millesime))].sort((a, b) => b - a));
	$effect(() => {
		if (millesimeVu === null || !millesimes.includes(millesimeVu)) millesimeVu = millesimes[0] ?? null;
	});
	/** Produits du millésime affiché, rangés par appellation */
	const groupes = $derived.by(() => {
		/** @type {Map<string, { nom: string, produits: any[] }>} */
		const m = new Map();
		for (const p of produits.filter((x) => x.millesime === millesimeVu).sort((a, b) => a.code_produit.localeCompare(b.code_produit))) {
			const r = refDe(p);
			const cle = r ? `${r.siqo ?? ''} ${r.appellation ?? ''}` : '';
			if (!m.has(cle)) m.set(cle, { nom: r ? r.appellation || r.libelle : 'À rattacher au référentiel', produits: [] });
			m.get(cle)?.produits.push(p);
		}
		return [...m.entries()].sort(([a, x], [b, y]) => (a ? 0 : 1) - (b ? 0 : 1) || x.nom.localeCompare(y.nom, 'fr'));
	});
	const cuveesDe = (/** @type {string} */ id) => cuvees.filter((c) => c.produit_id === id);
	const sansProduit = $derived(cuvees.filter((c) => !c.produit_id || !produits.some((p) => p.id === c.produit_id)));

	// ------------------------------------------------ contenance et codes
	/** Tranche de contenant d'après la contenance (cl) @param {number | null | undefined} cl */
	const tranche = (cl) => (!cl ? null : cl < 200 ? 'Moins de 2 L' : cl <= 1000 ? '2 à 10 L' : 'Plus de 10 L');
	/** @param {number | null | undefined} cl */
	const contenance = (cl) => (!cl ? '' : cl < 100 ? `${String(cl).replace('.', ',')} cl` : `${String(cl / 100).replace('.', ',')} L`);
	/** @param {any} c */
	function codes(c) {
		const r = refDe(produits.find((x) => x.id === c.produit_id));
		const cont = tranche(c.contenance_cl) ?? c.contenant;
		const nc8 = CONTENANTS.find(([nom]) => nom === cont)?.[1];
		return { nc8: (nc8 && r?.[nc8]) || '', interpro: (nc8 && r?.[nc8.replace('nc8_', 'interpro_')]) || '', negociant: r?.code_negociant || '' };
	}

	/** @param {number | null} v */
	const nombre = (v) => (v === null || v === undefined ? '' : Number(v).toLocaleString('fr-FR', { maximumFractionDigits: 4 }));
	/** @param {string | number | null | undefined} s */
	const lireNombre = (s) => {
		const t = String(s ?? '').replace(/\s/g, '').replace(',', '.');
		return t === '' || !Number.isFinite(Number(t)) ? null : Number(t);
	};

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
			return true;
		} catch (e) {
			erreur = messageErreur(e);
			return false;
		}
	}

	// ------------------------------------------------ produits
	function nouveauProduit() {
		editionCuvee = null;
		editionProduit = { millesime: String(millesimeVu ?? new Date().getFullYear()), code_produit: '', code_inao: '', nom: '', mention: '', cave_particuliere_hl: '', revendicable_hl: '', chercher: true };
	}
	/** @param {any} p */
	function editerProduit(p) {
		editionCuvee = null;
		editionProduit = { ...p, millesime: String(p.millesime), code_inao: p.code_inao ?? '', cave_particuliere_hl: p.cave_particuliere_hl ?? '', revendicable_hl: p.revendicable_hl ?? '', chercher: !p.code_inao };
	}
	/** Produit confirmé dans le référentiel : un nouveau produit est créé tout de suite @param {any} r */
	async function choisirRef(r) {
		const e = editionProduit;
		if (!e) return;
		refs.set(r.code_inao, r);
		refs = new Map(refs);
		e.code_inao = r.code_inao;
		e.code_produit = r.code_inao;
		e.nom = r.libelle;
		e.chercher = false;
		if (!e.id) await enregistrerProduit();
	}
	async function enregistrerProduit() {
		const e = editionProduit;
		if (!e?.code_produit?.trim() || !(Number(e.millesime) > 1900)) return;
		const valeurs = {
			millesime: Number(e.millesime),
			code_produit: e.code_produit.trim().toUpperCase(),
			nom: e.nom?.trim() || null,
			...(e.code_inao ? { code_inao: e.code_inao } : {}),
			mention: e.mention?.trim() || null,
			cave_particuliere_hl: lireNombre(e.cave_particuliere_hl),
			revendicable_hl: lireNombre(e.revendicable_hl)
		};
		if (produits.some((x) => x.id !== e.id && x.millesime === valeurs.millesime && x.code_produit === valeurs.code_produit)) {
			erreur = `Le produit ${valeurs.code_produit} existe déjà pour ${valeurs.millesime}.`;
			return;
		}
		const ok = await agir(async () => {
			if (e.id) {
				const { error } = await supabase.from('produits').update(valeurs).eq('id', e.id);
				if (error) throw error;
				Object.assign(/** @type {any} */ (produits.find((p) => p.id === e.id)), valeurs);
			} else {
				const { data, error } = await supabase
					.from('produits')
					.insert({ ...valeurs, espace_id: entreprise.espace_id, client_id: entreprise.client_id, entreprise_id: entreprise.id })
					.select()
					.single();
				if (error) throw error;
				produits = [...produits, data];
			}
		});
		if (ok) {
			millesimeVu = valeurs.millesime;
			editionProduit = null;
		}
	}
	async function supprimerProduit() {
		const e = editionProduit;
		if (!e?.id) return;
		const n = cuveesDe(e.id).length;
		if (!(await confirmer(`Supprimer le produit « ${e.code_produit} » ?${n ? ` Ses ${n} cuvée${n > 1 ? 's' : ''} restent, sans produit.` : ''} Il part dans la corbeille pendant 30 jours.`))) return;
		const ok = await agir(async () => {
			const { error } = await supabase.from('produits').update({ deleted_at: new Date().toISOString() }).eq('id', e.id);
			if (error) throw error;
			produits = produits.filter((p) => p.id !== e.id);
		});
		if (ok) editionProduit = null;
	}

	/** Import validé de la déclaration : produits choisis mis à jour ou ajoutés, absents choisis mis à la corbeille
	 * @param {number} millesime @param {any[]} lignes @param {string} numero @param {any[]} aRetirer */
	async function importer(millesime, lignes, numero, aRetirer) {
		for (const p of aRetirer) {
			const { error } = await supabase.from('produits').update({ deleted_at: new Date().toISOString() }).eq('id', p.id);
			if (error) throw error;
			produits = produits.filter((x) => x.id !== p.id);
		}
		for (const l of lignes) {
			const valeurs = {
				millesime,
				code_produit: l.code.trim().toUpperCase(),
				nom: l.ref?.libelle || l.nom?.trim() || null,
				code_inao: l.code_inao || null,
				libelle_declaration: l.nom?.trim() || null,
				mention: l.mention?.trim() || null,
				cave_particuliere_hl: l.particuliere,
				vinification_hl: l.vinification,
				revendicable_hl: l.revendicable,
				source: 'declaration',
				declaration: numero || null
			};
			const existant = produits.find((p) => p.millesime === millesime && p.code_produit === valeurs.code_produit);
			if (existant) {
				const { error } = await supabase.from('produits').update(valeurs).eq('id', existant.id);
				if (error) throw error;
				Object.assign(existant, valeurs);
			} else {
				const { data, error } = await supabase
					.from('produits')
					.insert({ ...valeurs, espace_id: entreprise.espace_id, client_id: entreprise.client_id, entreprise_id: entreprise.id })
					.select()
					.single();
				if (error) throw error;
				produits = [...produits, data];
			}
		}
		millesimeVu = millesime;
		await chargerRefs();
	}

	// ------------------------------------------------ cuvées
	/** @param {any | null} p */
	function nouvelleCuvee(p) {
		editionProduit = null;
		editionCuvee = { nom: '', produit_id: p?.id ?? '', contenance_cl: '', bio: (p?.mention ?? '').toLowerCase() === 'bio', labels: [] };
	}
	/** @param {any} c */
	function editerCuvee(c) {
		editionProduit = null;
		editionCuvee = { ...c, produit_id: c.produit_id ?? '', contenance_cl: c.contenance_cl ?? '', labels: [...(c.labels ?? [])] };
	}
	async function enregistrerCuvee() {
		const e = editionCuvee;
		if (!e?.nom?.trim()) return;
		const p = produits.find((x) => x.id === e.produit_id);
		const cl = lireNombre(e.contenance_cl);
		const valeurs = {
			nom: e.nom.trim(),
			produit_id: p?.id ?? null,
			contenance_cl: cl,
			// repris du produit et de la contenance : codes et revendication restent justes
			...(p ? { appellation_id: p.appellation_id, millesime: String(p.millesime), couleur: refDe(p)?.couleur || null, type: refDe(p)?.type || null } : {}),
			...(cl ? { contenant: tranche(cl) } : {}),
			...(p && 'millesimes' in (cuvees[0] ?? { millesimes: [] }) ? { millesimes: [p.millesime] } : {}),
			bio: !!e.bio,
			...(labels.disponibles && labels.espaceId ? { labels: e.labels ?? [] } : {})
		};
		const ok = await agir(async () => {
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
		});
		if (ok) editionCuvee = null;
	}
	async function supprimerCuvee() {
		const e = editionCuvee;
		if (!e?.id || !(await confirmer(`Supprimer la cuvée « ${e.nom} » ? Elle part dans la corbeille pendant 30 jours.`))) return;
		const ok = await agir(async () => {
			const { error } = await supabase.from('cuvees').update({ deleted_at: new Date().toISOString() }).eq('id', e.id);
			if (error) throw error;
			cuvees = cuvees.filter((c) => c.id !== e.id);
		});
		if (ok) editionCuvee = null;
	}
	const listeProduits = $derived(
		[...produits].sort((a, b) => b.millesime - a.millesime || a.code_produit.localeCompare(b.code_produit)).map((p) => ({ id: p.id, libelle: `${p.millesime} · ${p.code_produit}${p.nom ? ` · ${p.nom}` : ''}` }))
	);
</script>

{#snippet stylo(/** @type {string} */ nom, /** @type {() => void} */ action)}
	<button type="button" class="icone" aria-label="Modifier {nom}" title="Modifier" onclick={action}>
		<svg viewBox="0 0 24 24" width="17" height="17" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM13.5 6.5l4 4" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
	</button>
{/snippet}

{#snippet formulaireCuvee()}
	<form class="carte formulaire" onsubmit={(ev) => (ev.preventDefault(), enregistrerCuvee())}>
		<div class="grille">
			<div><label for="cu-nom">Cuvée</label><input id="cu-nom" bind:value={editionCuvee.nom} /></div>
			<div>
				<label for="cu-cl">Contenance (cl)</label>
				<input id="cu-cl" inputmode="decimal" list="cu-contenances" bind:value={editionCuvee.contenance_cl} />
				<datalist id="cu-contenances">{#each CONTENANCES as c (c)}<option value={c}>{contenance(c)}</option>{/each}</datalist>
				{#if tranche(lireNombre(editionCuvee.contenance_cl))}<span class="doux petit">{tranche(lireNombre(editionCuvee.contenance_cl))}</span>{/if}
			</div>
			<div>
				<label for="cu-pr">Produit</label>
				<select id="cu-pr" bind:value={editionCuvee.produit_id}>
					<option value="">Aucun</option>
					{#each listeProduits as p (p.id)}<option value={p.id}>{p.libelle}</option>{/each}
				</select>
			</div>
		</div>
		<span class="titre-champ">Labels</span>
		<div class="pastilles">
			<label class="pastille-choix" class:choisi={editionCuvee.bio}><input type="checkbox" class="visuellement-cache" bind:checked={editionCuvee.bio} /> Bio</label>
			{#each labels.liste as lb (lb.id)}
				<label class="pastille-choix" class:choisi={editionCuvee.labels?.includes(lb.id)}>
					<input
						type="checkbox"
						class="visuellement-cache"
						checked={editionCuvee.labels?.includes(lb.id)}
						onchange={(ev) => (editionCuvee.labels = ev.currentTarget.checked ? [...(editionCuvee.labels ?? []), lb.id] : (editionCuvee.labels ?? []).filter((/** @type {string} */ x) => x !== lb.id))}
					/>
					{lb.nom}
				</label>
			{/each}
			<a class="pastille-choix lien-ref" href="/documents?onglet=labels">+ Label</a>
		</div>
		<div class="actions">
			{#if editionCuvee.id}<button type="button" class="lien danger" onclick={supprimerCuvee}>Supprimer</button>{/if}
			<span class="espace"></span>
			<button type="button" class="lien" onclick={() => (editionCuvee = null)}>Annuler</button>
			<button type="submit" class="bouton" disabled={!editionCuvee.nom?.trim()}>Enregistrer</button>
		</div>
	</form>
{/snippet}

{#snippet ligneCuvee(/** @type {any} */ c)}
	{@const k = codes(c)}
	<li class="cuvee">
		<span class="nom-cuvee">
			{c.nom}
			{#if c.bio}<span class="label">Bio</span>{/if}
			{#each c.labels ?? [] as id (id)}{#if nomLabel(id)}<span class="label">{nomLabel(id)}</span>{/if}{/each}
		</span>
		<span class="doux">{contenance(c.contenance_cl) || c.contenant || ''}</span>
		<span class="codes">
			<span>NC8 {#if k.nc8}<span class="code">{k.nc8}</span>{:else}<span class="manquant">Manquant</span>{/if}</span>
			<span>Interpro {#if k.interpro}<span class="code">{k.interpro}</span>{:else}<span class="manquant">Manquant</span>{/if}</span>
			<span>Négociant {#if k.negociant}<span class="code">{k.negociant}</span>{:else}<span class="manquant">Manquant</span>{/if}</span>
		</span>
		{@render stylo(c.nom, () => editerCuvee(c))}
	</li>
	{#if editionCuvee?.id === c.id}{@render formulaireCuvee()}{/if}
{/snippet}

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if disponible}
	<div class="barre">
		{#if millesimes.length}
			<div class="millesimes" role="tablist" aria-label="Millésime">
				{#each millesimes as m (m)}<button role="tab" aria-selected={millesimeVu === m} onclick={() => (millesimeVu = m)}>{m}</button>{/each}
			</div>
		{/if}
		<span class="espace"></span>
		<button type="button" class="bouton secondaire" onclick={() => ((chargement = true), (editionProduit = null), (editionCuvee = null))}>Charger</button>
		<button type="button" class="bouton" onclick={nouveauProduit}>+ Produit</button>
	</div>

	{#if chargement}
		<ChargementDeclaration produitsExistants={produits} espaceId={entreprise.espace_id} entrepriseNom={entreprise.nom} onimport={importer} onfermer={() => (chargement = false)} />
	{/if}

	{#if editionProduit && !editionProduit.id}
		{@render formulaireProduit()}
	{/if}

	{#each groupes as [cle, g] (cle)}
		<section class="carte groupe">
			<h3>{g.nom}</h3>
			{#each g.produits as p (p.id)}
				<article class="produit">
					<div class="ligne-produit">
						<div class="ident">
							<span class="code-produit">{p.code_inao ?? p.code_produit}</span>
							<span>{refDe(p)?.libelle ?? p.nom ?? ''}</span>
							{#if !p.code_inao}<button type="button" class="lien manquant" onclick={() => editerProduit(p)}>À rattacher</button>{/if}
							{#if p.mention}<span class="label">{p.mention}</span>{/if}
						</div>
						<div class="chiffres doux">
							{#if p.cave_particuliere_hl != null}<span>Cave particulière {nombre(p.cave_particuliere_hl)} hl</span>{/if}
							{#if p.revendicable_hl != null}<span>Revendicable {nombre(p.revendicable_hl)} hl</span>{/if}
						</div>
						<button type="button" class="lien ajout" onclick={() => nouvelleCuvee(p)}>+ Cuvée</button>
						{@render stylo(p.code_produit, () => editerProduit(p))}
					</div>
					{#if editionProduit?.id === p.id}{@render formulaireProduit()}{/if}
					{#if cuveesDe(p.id).length || (editionCuvee && !editionCuvee.id && editionCuvee.produit_id === p.id)}
						<ul class="cuvees">
							{#each cuveesDe(p.id) as c (c.id)}{@render ligneCuvee(c)}{/each}
						</ul>
					{/if}
					{#if editionCuvee && !editionCuvee.id && editionCuvee.produit_id === p.id}{@render formulaireCuvee()}{/if}
				</article>
			{/each}
		</section>
	{/each}

	{#if sansProduit.length || (editionCuvee && !editionCuvee.id && !editionCuvee.produit_id)}
		<section class="carte groupe">
			<h3>Cuvées sans produit</h3>
			<ul class="cuvees">
				{#each sansProduit as c (c.id)}{@render ligneCuvee(c)}{/each}
			</ul>
			{#if editionCuvee && !editionCuvee.id && !editionCuvee.produit_id}{@render formulaireCuvee()}{/if}
		</section>
	{/if}
{/if}

{#snippet formulaireProduit()}
	<form class="carte formulaire" onsubmit={(ev) => (ev.preventDefault(), enregistrerProduit())}>
		<div class="grille">
			<div><label for="pr-mil">Millésime</label><input id="pr-mil" inputmode="numeric" bind:value={editionProduit.millesime} /></div>
			<div class="large">
				<span class="titre-champ">Produit</span>
				{#if editionProduit.chercher}
					<RechercheReferentiel id="pr-ref" espaceId={entreprise.espace_id} onchoisir={choisirRef} onannuler={editionProduit.id ? () => (editionProduit.chercher = false) : () => (editionProduit = null)} />
				{:else}
					<span class="produit-ref">
						<span class="code-produit">{editionProduit.code_inao || editionProduit.code_produit}</span>
						{refs.get(editionProduit.code_inao)?.libelle ?? editionProduit.nom ?? ''}
						<button type="button" class="lien" onclick={() => (editionProduit.chercher = true)}>Changer</button>
					</span>
				{/if}
			</div>
			{#if editionProduit.id}
			<div><label for="pr-men">Mention</label><input id="pr-men" bind:value={editionProduit.mention} /></div>
			<div><label for="pr-cp">Cave particulière (hl)</label><input id="pr-cp" inputmode="decimal" bind:value={editionProduit.cave_particuliere_hl} /></div>
			<div><label for="pr-rev">Revendicable (hl)</label><input id="pr-rev" inputmode="decimal" bind:value={editionProduit.revendicable_hl} /></div>
			{/if}
		</div>
		{#if !editionProduit.chercher}
			<div class="actions">
				{#if editionProduit.id}<button type="button" class="lien danger" onclick={supprimerProduit}>Supprimer</button>{/if}
				<span class="espace"></span>
				<button type="button" class="lien" onclick={() => (editionProduit = null)}>Annuler</button>
				<button type="submit" class="bouton" disabled={!editionProduit.code_produit?.trim()}>Enregistrer</button>
			</div>
		{/if}
	</form>
{/snippet}

<style>
	.barre {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.6rem;
		margin: 1rem 0;
	}
	.espace {
		flex: 1;
	}
	.millesimes {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
	}
	.millesimes button {
		padding: 0.35rem 0.85rem;
		border: 1px solid var(--bord);
		border-radius: 999px;
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
		font: inherit;
	}
	.millesimes button[aria-selected='true'] {
		background: var(--petrole);
		border-color: var(--petrole);
		color: var(--carte);
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.75rem 1rem;
		margin-bottom: 1rem;
	}
	.formulaire {
		padding: 1rem 1.25rem;
		margin: 0.5rem 0 0.75rem;
		background: var(--fond);
	}
	h3 {
		margin: 0.25rem 0 0.5rem;
		font-size: 1rem;
	}
	.produit {
		border-top: 1px solid var(--bord);
		padding: 0.6rem 0;
	}
	.ligne-produit {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem 0.75rem;
	}
	.ident {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.5rem;
		flex: 1 1 16rem;
		min-width: 0;
	}
	.code-produit {
		font-variant-numeric: tabular-nums;
		font-weight: 600;
	}
	.chiffres {
		display: flex;
		flex-wrap: wrap;
		gap: 0.2rem 0.9rem;
		font-size: 0.85rem;
	}
	.ajout {
		white-space: nowrap;
	}
	.cuvees {
		list-style: none;
		margin: 0.4rem 0 0 1.25rem;
		padding: 0;
	}
	.cuvee {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.3rem 0.9rem;
		padding: 0.35rem 0;
		border-top: 1px dashed var(--bord);
	}
	.nom-cuvee {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem;
		flex: 1 1 12rem;
	}
	.codes {
		display: flex;
		flex-wrap: wrap;
		gap: 0.2rem 0.8rem;
		font-size: 0.8rem;
		color: var(--texte-doux);
	}
	.label {
		padding: 0.1rem 0.5rem;
		border-radius: 999px;
		background: var(--accent-clair);
		font-size: 0.75rem;
	}
	.code {
		font-variant-numeric: tabular-nums;
	}
	.manquant {
		padding: 0.1rem 0.45rem;
		border-radius: 999px;
		background: var(--erreur-fond);
		color: var(--erreur);
		font-size: 0.75rem;
		font-weight: 600;
	}
	.grille {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 190px), 1fr));
		gap: 0 1rem;
	}
	.large {
		grid-column: 1 / -1;
		margin-bottom: 0.75rem;
	}
	.produit-ref {
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 0.6rem;
	}
	button.manquant {
		font-size: 0.85rem;
	}
	.titre-champ {
		display: block;
		font-weight: 600;
		margin: 0.75rem 0 0.35rem;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
	}
	.pastille-choix {
		margin: 0;
		padding: 0.3rem 0.75rem;
		border: 1px solid var(--bord);
		border-radius: 999px;
		background: var(--carte);
		font-weight: 400;
		cursor: pointer;
	}
	.pastille-choix.choisi {
		border-color: var(--citron);
		background: var(--accent-clair);
		font-weight: 600;
	}
	.lien-ref {
		border-style: dashed;
		text-decoration: none;
		color: inherit;
	}
	.actions {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		margin-top: 1rem;
	}
	.danger {
		color: var(--erreur);
	}
	.doux {
		color: var(--texte-doux);
	}
	.petit {
		font-size: 0.8rem;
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
</style>
