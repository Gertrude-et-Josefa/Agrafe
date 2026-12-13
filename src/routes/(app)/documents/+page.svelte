<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { page } from '$app/state';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { espaces, espaceActif } from '#lib/espace.svelte.js';
	import { nomClient, clientsActifs } from '#lib/referentiel.svelte.js';
	import { versHTML, basculerCase } from '#lib/markdown.js';
	import ImportNotion from './ImportNotion.svelte';
	import Sites from './Sites.svelte';
	import Labels from './Labels.svelte';
	import Trames from './Trames.svelte';
	import CahiersCharges from './CahiersCharges.svelte';
	import ReferentielVue from './ReferentielVue.svelte';
	import DeclarationsVue from './DeclarationsVue.svelte';
	let admin = $state(false);
	let vueReferentiel = $state(false);
	let vueDeclarations = $state(false);
	$effect(() => {
		supabase.rpc('est_administrateur').then(({ data }) => (admin = !!data));
	});

	let onglet = $state(/** @type {'documents' | 'cdc' | 'sites' | 'labels' | 'trames'} */ (['sites', 'labels', 'trames'].includes(page.url.searchParams.get('onglet') ?? '') ? page.url.searchParams.get('onglet') : 'documents'));
	let erreur = $state('');
	/** @type {any[]} */
	let dossiers = $state([]);
	/** @type {any[]} */
	let documents = $state([]);
	let pret = $state(false);
	let disponible = $state(true);
	/** @type {string | null} null = Tous */
	let dossier = $state(null);
	let recherche = $state('');
	/** @type {string | null} */
	let choisi = $state(null);
	/** @type {any | null} */
	let edition = $state(null);
	let ajoutDossier = $state(false);
	let nomDossier = $state('');
	let importer = $state(false);
	let nouveauCdc = $state(0);

	const viti = $derived(espaceActif()?.pack === 'viticole');

	async function charger() {
		const id = espaces.actifId;
		if (!id) return;
		const [d, x] = await Promise.all([
			supabase.from('dossiers').select('*').eq('espace_id', id).is('deleted_at', null).is('archived_at', null).order('ordre').order('nom'),
			supabase.from('documents').select('*').eq('espace_id', id).is('deleted_at', null).is('archived_at', null).order('updated_at', { ascending: false })
		]);
		if (d.error || x.error) {
			disponible = false;
			pret = true;
			return;
		}
		dossiers = d.data ?? [];
		documents = x.data ?? [];
		pret = true;
	}
	$effect(() => {
		void espaces.actifId;
		charger();
	});

	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
	const liste = $derived.by(() => {
		const q = sansAccent(recherche.trim());
		return documents.filter(
			(d) => (!dossier || d.dossier_id === dossier) && (!q || sansAccent(`${d.titre} ${d.contenu} ${d.etiquettes.join(' ')}`).includes(q))
		);
	});
	const doc = $derived(documents.find((d) => d.id === choisi) ?? null);
	const html = $derived(doc ? versHTML(doc.contenu) : '');

	/** @param {string} d */
	const jourCourt = (d) => new Date(d).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' });

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	async function creerDossier() {
		if (!nomDossier.trim()) return;
		await agir(async () => {
			const { data, error } = await supabase.from('dossiers').insert({ espace_id: espaces.actifId, nom: nomDossier.trim(), ordre: dossiers.length + 1 }).select().single();
			if (error) throw error;
			dossiers = [...dossiers, data];
			dossier = data.id;
			nomDossier = '';
			ajoutDossier = false;
		});
	}

	function nouveau() {
		if (onglet === 'cdc') {
			nouveauCdc++;
			return;
		}
		choisi = null;
		edition = { titre: '', contenu: '', dossier_id: dossier ?? '', client_id: '', etiquettes: '' };
	}

	/** @param {any} d */
	function modifier(d) {
		edition = { ...d, dossier_id: d.dossier_id ?? '', client_id: d.client_id ?? '', etiquettes: d.etiquettes.map((/** @type {string} */ e) => '#' + e).join(' ') };
	}

	async function enregistrer() {
		const e = edition;
		if (!e?.titre?.trim()) return;
		const valeurs = {
			titre: e.titre.trim(),
			contenu: e.contenu ?? '',
			dossier_id: e.dossier_id || null,
			client_id: e.client_id || null,
			etiquettes: String(e.etiquettes ?? '')
				.split(/#/)
				.map((x) => x.trim())
				.filter(Boolean)
		};
		await agir(async () => {
			if (e.id) {
				const { error } = await supabase.from('documents').update(valeurs).eq('id', e.id);
				if (error) throw error;
				Object.assign(/** @type {any} */ (documents.find((d) => d.id === e.id)), valeurs);
				choisi = e.id;
			} else {
				const { data, error } = await supabase.from('documents').insert({ ...valeurs, espace_id: espaces.actifId }).select().single();
				if (error) throw error;
				documents = [data, ...documents];
				choisi = data.id;
			}
			edition = null;
		});
	}

	/** @param {any} d */
	function dupliquer(d) {
		agir(async () => {
			const { data, error } = await supabase
				.from('documents')
				.insert({ espace_id: d.espace_id, titre: `${d.titre} (copie)`, contenu: d.contenu, dossier_id: d.dossier_id, client_id: d.client_id, etiquettes: d.etiquettes })
				.select()
				.single();
			if (error) throw error;
			documents = [data, ...documents];
			choisi = data.id;
		});
	}

	/** @param {any} d */
	async function archiver(d) {
		if (!(await confirmer(`Archiver « ${d.titre} » ?`))) return;
		agir(async () => {
			const { error } = await supabase.from('documents').update({ archived_at: new Date().toISOString() }).eq('id', d.id);
			if (error) throw error;
			documents = documents.filter((x) => x.id !== d.id);
			choisi = null;
		});
	}

	/** Case cochée dans le document affiché @param {Event} ev */
	function clicContenu(ev) {
		const cible = /** @type {HTMLElement} */ (ev.target);
		if (!(cible instanceof HTMLInputElement) || cible.dataset.case === undefined || !doc) return;
		const d = doc;
		const contenu = basculerCase(d.contenu, Number(cible.dataset.case), cible.checked);
		agir(async () => {
			const { error } = await supabase.from('documents').update({ contenu }).eq('id', d.id);
			if (error) throw error;
			d.contenu = contenu;
		});
	}

	const crayon = 'M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3';
	const copie = 'M8 8h11v11H8zM5 16V5h11';
	const archive = 'M4 7h16v3H4zM6 10v9h12v-9M10 14h4';
</script>

{#snippet icone(/** @type {string} */ d)}
	<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path {d} fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
{/snippet}

<div class="haut">
	<h1>Référentiel</h1>
	<div class="actions">
		{#if onglet === 'documents'}<button class="bouton secondaire" onclick={() => (importer = true)}>Importer</button>{/if}
		{#if onglet !== 'sites' && onglet !== 'labels' && onglet !== 'trames'}<button class="bouton" onclick={nouveau}>{onglet === 'cdc' ? '+ Cahier des charges' : '+ Nouveau document'}</button>{/if}
	</div>
</div>

<div class="onglets" role="tablist" aria-label="Documents">
	<button role="tab" aria-selected={onglet === 'documents'} onclick={() => (onglet = 'documents')}>Documents</button>
	{#if viti}<button role="tab" aria-selected={onglet === 'cdc'} onclick={() => (onglet = 'cdc')}>Cahiers des charges</button>{/if}
	<button role="tab" aria-selected={onglet === 'sites'} onclick={() => (onglet = 'sites')}>Sites</button>
	{#if viti}<button role="tab" aria-selected={onglet === 'labels'} onclick={() => (onglet = 'labels')}>Labels</button>{/if}
	{#if viti}<button role="tab" aria-selected={onglet === 'trames'} onclick={() => (onglet = 'trames')}>Trames</button>{/if}
</div>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if !disponible}
	<p class="message erreur">Documents : la base n'est pas encore à jour (migration 13 à passer dans Supabase).</p>
{:else if onglet === 'sites'}
	<Sites />
{:else if onglet === 'labels' && viti}
	<Labels />
{:else if onglet === 'trames' && viti}
	<Trames />
{:else if onglet === 'cdc' && viti}
	<CahiersCharges nouveau={nouveauCdc} />
{:else if pret}
	<div class="disposition">
		<nav class="dossiers" aria-label="Dossiers">
			{#if admin}
				<button class:actif={vueReferentiel} onclick={() => ((vueReferentiel = true), (vueDeclarations = false))}>Référentiel viticole</button>
			{/if}
			{#if admin || espaceActif()?.packs?.length}
				<button class:actif={vueDeclarations} onclick={() => ((vueDeclarations = true), (vueReferentiel = false))}>Déclarations</button>
			{/if}
			<button class:actif={!dossier && !vueReferentiel && !vueDeclarations} onclick={() => ((dossier = null), (vueReferentiel = false), (vueDeclarations = false))}>Tous</button>
			{#each dossiers as d (d.id)}
				<button class:actif={dossier === d.id && !vueReferentiel && !vueDeclarations} onclick={() => ((dossier = d.id), (vueReferentiel = false), (vueDeclarations = false))}>{d.nom}</button>
			{/each}
			{#if ajoutDossier}
				<form onsubmit={(e) => (e.preventDefault(), creerDossier())}>
					<label for="nv-dossier" class="visuellement-cache">Nom du dossier</label>
					<input id="nv-dossier" bind:value={nomDossier} />
				</form>
			{:else}
				<button class="ajout" onclick={() => (ajoutDossier = true)}>+ Dossier</button>
			{/if}
		</nav>

		{#if vueReferentiel}
			<ReferentielVue />
		{:else if vueDeclarations}
			<DeclarationsVue />
		{:else}
		<section class="carte liste">
			<label for="rech-doc" class="visuellement-cache">Rechercher</label>
			<input id="rech-doc" type="search" placeholder="Rechercher" bind:value={recherche} />
			<ul>
				{#each liste as d (d.id)}
					<li>
						<button class:actif={d.id === choisi} onclick={() => ((choisi = d.id), (edition = null))}>
							<span><strong>{d.titre}</strong><small>{d.client_id ? nomClient(d.client_id) : 'Tous les clients'}</small></span>
							<small>{jourCourt(d.updated_at)}</small>
						</button>
					</li>
				{:else}
					<li class="vide">Aucun document.</li>
				{/each}
			</ul>
		</section>

		{#if edition}
			<article class="carte document">
				<form onsubmit={(e) => (e.preventDefault(), enregistrer())}>
					<label for="doc-titre">Titre</label>
					<input id="doc-titre" bind:value={edition.titre} />
					<div class="grille">
						<div>
							<label for="doc-dossier">Dossier</label>
							<select id="doc-dossier" bind:value={edition.dossier_id}>
								<option value=""></option>
								{#each dossiers as d (d.id)}<option value={d.id}>{d.nom}</option>{/each}
							</select>
						</div>
						<div>
							<label for="doc-client">Client</label>
							<ChoixCreation id="doc-client" bind:value={edition.client_id} vide="Tous les clients" options={clientsActifs().map((c) => ({ id: c.id, libelle: c.nom }))} />
						</div>
					</div>
					<label for="doc-etiq">Étiquettes</label>
					<input id="doc-etiq" bind:value={edition.etiquettes} placeholder="#Certification bio" />
					<label for="doc-contenu">Contenu</label>
					<textarea id="doc-contenu" rows="16" bind:value={edition.contenu}></textarea>
					<div class="pied">
						<button type="button" class="lien" onclick={() => (edition = null)}>Annuler</button>
						<button type="submit" class="bouton">Enregistrer</button>
					</div>
				</form>
			</article>
		{:else if doc}
			<article class="carte document">
				<div class="tete">
					<h2>{doc.titre}</h2>
					<span class="outils">
						<button class="icone" aria-label="Modifier" title="Modifier" onclick={() => modifier(doc)}>{@render icone(crayon)}</button>
						<button class="icone" aria-label="Dupliquer" title="Dupliquer" onclick={() => dupliquer(doc)}>{@render icone(copie)}</button>
						<button class="icone" aria-label="Archiver" title="Archiver" onclick={() => archiver(doc)}>{@render icone(archive)}</button>
					</span>
				</div>
				{#if doc.etiquettes.length}
					<div class="etiquettes">{#each doc.etiquettes as e (e)}<span>#{e}</span>{/each}</div>
				{/if}
				<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
				<div class="contenu-md" onclick={clicContenu}>{@html html}</div>
			</article>
		{/if}
		{/if}
	</div>
{/if}

<p class="contact">Besoin de faire évoluer Agrafe ? <a href="mailto:contact@gertrudeetjosefa.fr">Contactez-nous</a></p>

{#if importer}
	<ImportNotion {dossiers} dossierId={dossier} onfermer={() => (importer = false)} onimporte={(docs, nouveaux) => { documents = [...docs, ...documents]; dossiers = [...dossiers, ...nouveaux]; }} />
{/if}

<style>
	.contact {
		margin: 1.5rem 0 0;
		text-align: center;
		color: var(--texte-doux);
		font-size: 0.88rem;
	}
	h1 {
		margin: 0;
	}
	.haut {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.75rem;
		margin-bottom: 1rem;
	}
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.6rem;
	}
	.onglets {
		display: flex;
		gap: 0.1rem;
		overflow-x: auto;
		margin-bottom: 1rem;
		border-bottom: 1px solid var(--bord);
	}
	.onglets button {
		font: inherit;
		background: none;
		border: 0;
		border-bottom: 3px solid transparent;
		margin-bottom: -1px;
		padding: 0.6rem 0.9rem;
		color: var(--texte-doux);
		cursor: pointer;
		white-space: nowrap;
	}
	.onglets button[aria-selected='true'] {
		color: var(--encre);
		font-weight: 600;
		border-bottom-color: var(--citron);
	}
	.disposition {
		display: flex;
		flex-wrap: wrap;
		gap: 1.25rem;
		align-items: flex-start;
	}
	.dossiers {
		flex: 0 0 190px;
		display: flex;
		flex-direction: column;
		gap: 0.25rem;
	}
	.dossiers > button {
		font: inherit;
		text-align: left;
		padding: 0.55rem 0.75rem;
		border: 1px solid transparent;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
	}
	.dossiers > button.actif {
		background: var(--carte);
		border-color: var(--corail);
		font-weight: 600;
	}
	.dossiers .ajout {
		align-self: flex-start;
		margin-top: 0.4rem;
		border: 1px dashed var(--bord);
		border-radius: 999px;
		font-size: 0.9rem;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		min-width: 0;
	}
	.liste {
		flex: 1 1 240px;
		max-width: 320px;
		padding: 0.75rem;
	}
	.liste ul {
		list-style: none;
		margin: 0.5rem 0 0;
		padding: 0;
	}
	.liste li button {
		width: 100%;
		display: flex;
		justify-content: space-between;
		gap: 0.5rem;
		text-align: left;
		font: inherit;
		padding: 0.7rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
	}
	.liste li button.actif {
		background: var(--accent-clair);
	}
	.liste li span {
		display: flex;
		flex-direction: column;
		gap: 0.1rem;
		min-width: 0;
	}
	small,
	.vide {
		color: var(--texte-doux);
		font-size: 0.82rem;
	}
	.vide {
		padding: 0.7rem;
	}
	.document {
		flex: 999 1 380px;
	}
	.tete {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 0.5rem;
	}
	h2 {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.5rem;
	}
	.outils {
		display: flex;
	}
	.icone {
		width: 2.1rem;
		height: 2.1rem;
		display: grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.etiquettes {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		margin-top: 0.6rem;
	}
	.etiquettes span {
		padding: 0.2rem 0.6rem;
		border-radius: 999px;
		background: var(--erreur-fond);
		color: var(--erreur);
		font-size: 0.82rem;
	}
	.grille {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0 1rem;
	}
	textarea {
		width: 100%;
		box-sizing: border-box;
		font-family: inherit;
	}
	.pied {
		display: flex;
		justify-content: flex-end;
		gap: 0.75rem;
		margin-top: 1rem;
	}
	.contenu-md :global(h2),
	.contenu-md :global(h3),
	.contenu-md :global(h4) {
		margin: 1rem 0 0.4rem;
		font-size: 1.05rem;
		color: var(--petrole);
	}
	.contenu-md :global(.md-cases) {
		list-style: none;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.contenu-md :global(.md-case) {
		display: flex;
		gap: 0.6rem;
		align-items: flex-start;
	}
	.contenu-md :global(.md-case input) {
		width: 1.1rem;
		height: 1.1rem;
		flex: none;
		margin-top: 0.2rem;
	}
	.contenu-md :global(.md-fait) {
		color: var(--texte-doux);
		text-decoration: line-through;
	}
	.contenu-md :global(.md-tableau) {
		position: relative;
		overflow-x: auto;
	}
	.contenu-md :global(table) {
		width: 100%;
		border-collapse: collapse;
		margin: 0.6rem 0;
	}
	.contenu-md :global(th),
	.contenu-md :global(td) {
		text-align: left;
		padding: 0.45rem 0.5rem;
		border-bottom: 1px solid var(--bord);
	}
	.contenu-md :global(th) {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	@media (max-width: 700px) {
		.dossiers {
			flex: 1 1 100%;
			flex-direction: row;
			flex-wrap: wrap;
		}
		.liste {
			max-width: none;
		}
	}
</style>
