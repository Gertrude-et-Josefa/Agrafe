<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { espaces } from '#lib/espace.svelte.js';
	import { lireCSV } from '#lib/base.svelte.js';
	import { csvVersMarkdown } from '#lib/markdown.js';

	/**
	 * Import d'un export Notion (« Markdown & CSV ») : fichiers .md, .csv ou l'archive .zip.
	 * @type {{ dossiers: any[], dossierId: string | null, onfermer: () => void, onimporte: (docs: any[], nouveaux: any[]) => void }}
	 */
	let { dossiers, dossierId, onfermer, onimporte } = $props();

	/** @type {{ titre: string, contenu: string, dossier: string }[]} */
	let pages = $state([]);
	// svelte-ignore state_referenced_locally
	let destination = $state(dossierId ?? '');
	let erreur = $state('');
	let envoi = $state(false);
	let lecture = $state(false);

	// « Ma page 1a2b3c…(32 caractères).md » → « Ma page »
	const nomPropre = (/** @type {string} */ n) =>
		n
			.replace(/\.(md|markdown|txt|csv|docx)$/i, '')
			.replace(/\s+[0-9a-f]{32}$/i, '')
			.replace(/_all$/i, '')
			.trim();

	/** @param {string} nom @param {string} texte @param {string} dossier */
	function versPage(nom, texte, dossier) {
		if (/\.csv$/i.test(nom)) return { titre: nomPropre(nom.split('/').pop() ?? nom), contenu: csvVersMarkdown(lireCSV(texte)), dossier };
		let contenu = texte.replace(/^﻿/, '');
		let titre = nomPropre(nom.split('/').pop() ?? nom);
		const h = contenu.match(/^#\s+(.+)\n?/);
		if (h) {
			titre = h[1].trim();
			contenu = contenu.slice(h[0].length).trimStart();
		}
		// Liens internes Notion (pages.md) : on garde seulement le texte
		contenu = contenu.replace(/\[([^\]]+)\]\((?!https?:)[^)]*\)/g, '$1');
		return { titre, contenu, dossier };
	}

	/** @param {Event} e */
	async function lire(e) {
		const fichiers = [...(/** @type {HTMLInputElement} */ (e.currentTarget).files ?? [])];
		lecture = true;
		erreur = '';
		try {
			/** @type {{ titre: string, contenu: string, dossier: string }[]} */
			const res = [];
			for (const f of fichiers) {
				if (/\.zip$/i.test(f.name)) {
					const JSZip = (await import('jszip')).default;
					/** @param {any} zip */
					const parcourir = async (zip) => {
						for (const entree of Object.values(zip.files)) {
							const ent = /** @type {any} */ (entree);
							if (ent.dir) continue;
							if (/\.zip$/i.test(ent.name)) await parcourir(await JSZip.loadAsync(await ent.async('arraybuffer')));
							else if (/\.(md|markdown|txt|csv)$/i.test(ent.name)) {
								const parties = ent.name.split('/');
								const dossier = parties.length > 1 ? nomPropre(parties[parties.length - 2]) : '';
								res.push(versPage(ent.name, await ent.async('string'), dossier));
							}
						}
					};
					await parcourir(await JSZip.loadAsync(f));
				} else if (/\.docx$/i.test(f.name)) {
					// Word : converti en Markdown (titres, listes, gras)
					const mammoth = /** @type {any} */ (await import('mammoth'));
					const { value } = await (mammoth.default ?? mammoth).convertToMarkdown({ arrayBuffer: await f.arrayBuffer() });
					res.push(versPage(f.name, String(value).replace(/\\([.\-()!#])/g, '$1'), ''));
				} else if (/\.(md|markdown|txt|csv)$/i.test(f.name)) res.push(versPage(f.name, await f.text(), ''));
			}
			pages = res.filter((p) => p.titre);
			if (!pages.length) erreur = 'Aucune page trouvée dans ce fichier.';
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			lecture = false;
		}
	}

	async function importer() {
		envoi = true;
		erreur = '';
		try {
			/** @type {any[]} */
			const nouveaux = [];
			let cible = destination || null;
			if (destination === 'nouveau') {
				const { data, error } = await supabase.from('dossiers').insert({ espace_id: espaces.actifId, nom: 'Import', ordre: dossiers.length + 1 }).select().single();
				if (error) throw error;
				nouveaux.push(data);
				cible = data.id;
			}
			const lignes = pages.map((p) => ({ espace_id: espaces.actifId, titre: p.titre.slice(0, 300), contenu: p.contenu, dossier_id: cible, origine: 'notion' }));
			/** @type {any[]} */
			const crees = [];
			for (let i = 0; i < lignes.length; i += 100) {
				const { data, error } = await supabase.from('documents').insert(lignes.slice(i, i + 100)).select();
				if (error) throw error;
				crees.push(...(data ?? []));
			}
			onimporte(crees, nouveaux);
			onfermer();
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			envoi = false;
		}
	}
</script>

<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && !envoi && onfermer()}>
	<section class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-notion">
		<h2 id="titre-notion">Importer</h2>
		<label for="notion-fichier">Fichier</label>
		<input id="notion-fichier" type="file" multiple accept=".docx,.md,.markdown,.txt,.csv,.zip" onchange={lire} disabled={lecture || envoi} />
		<label for="notion-dossier">Dossier</label>
		<select id="notion-dossier" bind:value={destination}>
			<option value="">Aucun</option>
			{#each dossiers as d (d.id)}<option value={d.id}>{d.nom}</option>{/each}
			<option value="nouveau">Nouveau dossier « Import »</option>
		</select>
		{#if pages.length}
			<ul class="pages">
				{#each pages.slice(0, 50) as p, i (i)}<li>{p.titre}</li>{/each}
				{#if pages.length > 50}<li class="doux">+ {pages.length - 50}</li>{/if}
			</ul>
		{/if}
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		<div class="pied">
			<button class="bouton secondaire" onclick={onfermer} disabled={envoi}>Annuler</button>
			<button class="bouton" onclick={importer} disabled={envoi || !pages.length}>{envoi ? 'Import…' : `Importer${pages.length ? ` ${pages.length}` : ''}`}</button>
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
		max-width: 560px;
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
	.pages {
		margin: 1rem 0 0;
		padding-left: 1.2rem;
		max-height: 14rem;
		overflow: auto;
	}
	.doux {
		color: var(--texte-doux);
	}
	.pied {
		display: flex;
		justify-content: flex-end;
		gap: 0.6rem;
		margin-top: 1rem;
	}
</style>
