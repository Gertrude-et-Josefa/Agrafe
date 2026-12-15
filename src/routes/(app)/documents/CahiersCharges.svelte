<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { espaces } from '#lib/espace.svelte.js';
	import { versHTML } from '#lib/markdown.js';

	/** @type {{ nouveau: number }} compteur : augmente quand on clique sur « + Cahier des charges » */
	let { nouveau } = $props();

	let erreur = $state('');
	/** @type {any[]} */
	let cahiers = $state([]);
	/** @type {any[]} */
	let fichiers = $state([]);
	/** @type {string | null} */
	let choisi = $state(null);
	let recherche = $state('');
	/** @type {any | null} */
	let creation = $state(null);
	let editionResume = $state(false);
	let resume = $state('');
	let envoi = $state(false);
	/** @type {string | null} */
	let apercu = $state(null);

	async function charger() {
		const id = espaces.actifId;
		if (!id) return;
		const { data, error } = await supabase.from('cahiers_charges').select('*').eq('espace_id', id).is('deleted_at', null).is('archived_at', null).order('nom');
		if (error) return (erreur = messageErreur(error));
		cahiers = data ?? [];
		const ids = cahiers.map((c) => c.fichier_id).filter(Boolean);
		if (ids.length) fichiers = (await supabase.from('fichiers').select('*').in('id', ids)).data ?? [];
		if (!choisi && cahiers.length) choisi = cahiers[0].id;
	}
	$effect(() => {
		void espaces.actifId;
		charger();
	});

	let dernierNouveau = 0;
	$effect(() => {
		if (nouveau > dernierNouveau) {
			dernierNouveau = nouveau;
			creation = { nom: '', version: '' };
		}
	});

	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
	const liste = $derived(cahiers.filter((c) => !recherche.trim() || sansAccent(c.nom).includes(sansAccent(recherche.trim()))));
	const cdc = $derived(cahiers.find((c) => c.id === choisi) ?? null);
	const fichier = $derived(cdc ? (fichiers.find((f) => f.id === cdc.fichier_id) ?? null) : null);

	// Aperçu du PDF par un lien temporaire
	$effect(() => {
		const f = fichier;
		apercu = null;
		if (!f || !/pdf/i.test(f.type ?? f.nom)) return;
		supabase.storage
			.from('fichiers')
			.createSignedUrl(f.chemin, 3600)
			.then(({ data }) => (apercu = data?.signedUrl ?? null));
	});

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {File} f */
	async function televerser(f) {
		const id = crypto.randomUUID();
		const chemin = `${espaces.actifId}/${id}/${f.name.replace(/[^\w.\-]+/g, '_')}`;
		const { error } = await supabase.storage.from('fichiers').upload(chemin, f, { contentType: f.type || undefined });
		if (error) throw error;
		const { data, error: e2 } = await supabase.from('fichiers').insert({ espace_id: espaces.actifId, chemin, nom: f.name, taille: f.size, type: f.type || null }).select().single();
		if (e2) throw e2;
		fichiers = [...fichiers, data];
		return data;
	}

	async function creer() {
		if (!creation?.nom?.trim()) return;
		await agir(async () => {
			envoi = true;
			const nf = creation.fichier ? await televerser(creation.fichier) : null;
			const { data, error } = await supabase
				.from('cahiers_charges')
				.insert({ espace_id: espaces.actifId, nom: creation.nom.trim(), version: creation.version?.trim() || null, fichier_id: nf?.id ?? null })
				.select()
				.single();
			if (error) throw error;
			cahiers = [...cahiers, data].sort((a, b) => a.nom.localeCompare(b.nom, 'fr'));
			choisi = data.id;
			creation = null;
		}).finally(() => (envoi = false));
	}

	/** @param {Event} e */
	function remplacer(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const f = input.files?.[0];
		const c = cdc;
		if (!f || !c) return;
		envoi = true;
		agir(async () => {
			const nf = await televerser(f);
			const { error } = await supabase.from('cahiers_charges').update({ fichier_id: nf.id }).eq('id', c.id);
			if (error) throw error;
			c.fichier_id = nf.id;
			input.value = '';
		}).finally(() => (envoi = false));
	}

	async function archiver() {
		const c = cdc;
		if (!c || !(await confirmer(`Archiver « ${c.nom} » ?`))) return;
		agir(async () => {
			const { error } = await supabase.from('cahiers_charges').update({ archived_at: new Date().toISOString() }).eq('id', c.id);
			if (error) throw error;
			cahiers = cahiers.filter((x) => x.id !== c.id);
			choisi = cahiers[0]?.id ?? null;
		});
	}

	function enregistrerResume() {
		const c = cdc;
		if (!c) return;
		agir(async () => {
			const { error } = await supabase.from('cahiers_charges').update({ resume }).eq('id', c.id);
			if (error) throw error;
			c.resume = resume;
			editionResume = false;
		});
	}

	async function ouvrir() {
		if (!fichier) return;
		const { data } = await supabase.storage.from('fichiers').createSignedUrl(fichier.chemin, 300);
		if (data) window.open(data.signedUrl, '_blank', 'noopener');
	}

	const crayon = 'M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3';
	const archive = 'M4 7h16v3H4zM6 10v9h12v-9M10 14h4';
</script>

{#snippet icone(/** @type {string} */ d)}
	<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path {d} fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
{/snippet}

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

<div class="disposition">
	<section class="carte liste">
		<label for="rech-cdc" class="visuellement-cache">Rechercher</label>
		<input id="rech-cdc" type="search" placeholder="Rechercher" bind:value={recherche} />
		<ul>
			{#each liste as c (c.id)}
				<li>
					<button class:actif={c.id === choisi} onclick={() => ((choisi = c.id), (editionResume = false))}>
						<strong>{c.nom}</strong>{#if c.version}<small>{c.version}</small>{/if}
					</button>
				</li>
			{:else}
				<li class="vide">Aucun cahier des charges.</li>
			{/each}
		</ul>
	</section>

	<div class="colonne">
		{#if creation}
			<section class="carte">
				<form onsubmit={(e) => (e.preventDefault(), creer())}>
					<div class="grille">
						<div><label for="cdc-nom">Nom</label><input id="cdc-nom" bind:value={creation.nom} /></div>
						<div><label for="cdc-version">Version</label><input id="cdc-version" bind:value={creation.version} /></div>
					</div>
					<label class="bouton secondaire fichier-cdc">
						<input
							type="file"
							class="visuellement-cache"
							accept=".pdf,application/pdf,.doc,.docx"
							onchange={(ev) => {
								const f = ev.currentTarget.files?.[0];
								if (!f || !creation) return;
								creation.fichier = f;
								if (!creation.nom?.trim()) creation.nom = f.name.replace(/\.[^.]+$/, '');
							}}
						/>
						{creation.fichier ? creation.fichier.name : 'Choisir le fichier'}
					</label>
					<div class="pied">
						<button type="button" class="lien" onclick={() => (creation = null)}>Annuler</button>
						<button type="submit" class="bouton" disabled={envoi}>{envoi ? 'Envoi…' : 'Créer'}</button>
					</div>
				</form>
			</section>
		{/if}

		{#if cdc}
			<section class="carte">
				<div class="tete">
					<h2>{cdc.nom}{#if cdc.version} <small>{cdc.version}</small>{/if}</h2>
					<span class="outils">
						<label class="icone" title="Remplacer le fichier">
							<span class="visuellement-cache">Remplacer le fichier</span>
							<input type="file" class="visuellement-cache" accept=".pdf,application/pdf,.doc,.docx" onchange={remplacer} disabled={envoi} />
							{@render icone(crayon)}
						</label>
						<button class="icone" aria-label="Archiver" title="Archiver" onclick={archiver}>{@render icone(archive)}</button>
					</span>
				</div>
				{#if apercu}
					<iframe class="apercu" src={apercu} title={fichier?.nom}></iframe>
				{/if}
				{#if fichier}
					<button class="fichier" onclick={ouvrir}>{fichier.nom}</button>
				{:else}
					<label class="depot">
						<input type="file" class="visuellement-cache" accept=".pdf,application/pdf,.doc,.docx" onchange={remplacer} disabled={envoi} />
						{envoi ? 'Envoi…' : 'Déposer le fichier'}
					</label>
				{/if}
			</section>

			<section class="carte">
				<div class="tete">
					<h3>Mon résumé</h3>
					{#if !editionResume}
						<button class="icone" aria-label="Modifier le résumé" title="Modifier" onclick={() => ((resume = cdc.resume), (editionResume = true))}>{@render icone(crayon)}</button>
					{/if}
				</div>
				{#if editionResume}
					<label for="cdc-resume" class="visuellement-cache">Résumé</label>
					<textarea id="cdc-resume" rows="12" bind:value={resume}></textarea>
					<div class="pied">
						<button class="lien" onclick={() => (editionResume = false)}>Annuler</button>
						<button class="bouton" onclick={enregistrerResume}>Enregistrer</button>
					</div>
				{:else}
					<div class="contenu-md">{@html versHTML(cdc.resume)}</div>
				{/if}
			</section>
		{/if}
	</div>
</div>

<style>
	.fichier-cdc {
		display: inline-block;
		margin-top: 0.9rem;
		cursor: pointer;
		max-width: 100%;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.disposition {
		display: flex;
		flex-wrap: wrap;
		gap: 1.25rem;
		align-items: flex-start;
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
	small,
	.vide {
		color: var(--texte-doux);
		font-size: 0.82rem;
		font-weight: 400;
	}
	.vide {
		padding: 0.7rem;
	}
	.colonne {
		flex: 999 1 420px;
		min-width: 0;
		display: flex;
		flex-direction: column;
		gap: 1rem;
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
	h3 {
		margin: 0;
		font-size: 1.05rem;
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
		margin: 0;
	}
	.apercu {
		width: 100%;
		height: 480px;
		border: 0;
		border-radius: var(--rayon-champ);
		background: var(--gris-bleute);
		margin-top: 0.75rem;
	}
	.fichier,
	.depot {
		display: inline-flex;
		margin-top: 0.75rem;
		padding: 0.55rem 0.9rem;
		border: 1px dashed var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		font: inherit;
		cursor: pointer;
	}
	.grille {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0 1rem;
	}
	textarea {
		width: 100%;
		box-sizing: border-box;
		margin-top: 0.6rem;
	}
	.pied {
		display: flex;
		justify-content: flex-end;
		gap: 0.75rem;
		margin-top: 0.75rem;
	}
	.contenu-md :global(h2),
	.contenu-md :global(h3) {
		margin: 0.8rem 0 0.3rem;
		font-size: 1rem;
		color: var(--petrole);
	}
</style>
