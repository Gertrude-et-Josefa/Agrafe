<script>
	import { tick } from 'svelte';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { versHTML, basculerCase } from '#lib/markdown.js';
	import ChampFiche from '#lib/ChampFiche.svelte';

	/**
	 * Onglet « Relations » : conditions de la mission et notes de relation (Markdown, import .md ou export Notion)
	 * @type {{ client: any, champs: any[], onmaj: (colonne: string, v: any) => void, noteOuverte?: string | null }}
	 */
	let { client, champs, onmaj, noteOuverte = null } = $props();

	/** @type {any[]} */
	let notes = $state([]);
	let charge = $state(false);
	let erreur = $state('');
	let lecture = $state(false);
	/** @type {{ id: string | null, titre: string, contenu: string } | null} */
	let edition = $state(null);
	/** @type {HTMLInputElement | undefined} */
	let champFichier = $state();
	let surbrillance = $state('');
	/** pièces jointes des notes @type {any[]} */
	let fichiers = $state([]);
	/** note à laquelle on joint un fichier @type {string | null} */
	let cibleJointe = $state(null);
	/** @type {HTMLInputElement | undefined} */
	let champJointe = $state();
	const fichiersDe = (/** @type {string} */ nid) => fichiers.filter((f) => f.relation_id === nid);

	/** @param {() => Promise<void>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	$effect(() => {
		const cid = client.id;
		charge = false;
		supabase
			.from('notes_relation')
			.select('*')
			.eq('client_id', cid)
			.is('deleted_at', null)
			.order('created_at', { ascending: false })
			.then(({ data, error }) => {
				if (error) erreur = /notes_relation/.test(error.message) ? "Relations : la base n'est pas encore à jour (migration 53 à passer dans Supabase)." : messageErreur(error);
				notes = data ?? [];
				charge = true;
				const ids = notes.map((n) => n.id);
				if (ids.length)
					supabase
						.from('fichiers')
						.select('*')
						.in('relation_id', ids)
						.is('deleted_at', null)
						.order('created_at')
						.then((f) => (fichiers = f.data ?? []));
			});
	});

	// Arrivée depuis le Suivi : la note est mise en avant
	$effect(() => {
		const n = noteOuverte;
		if (!n || !charge) return;
		tick().then(() => {
			document.getElementById(`relation-${n}`)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
			surbrillance = n;
			setTimeout(() => (surbrillance = ''), 2500);
		});
	});

	// « Ma page 1a2b3c…(32 caractères).md » → « Ma page »
	const nomPropre = (/** @type {string} */ n) =>
		(n.split('/').pop() ?? n)
			.replace(/\.(md|markdown|txt)$/i, '')
			.replace(/\s+[0-9a-f]{32}$/i, '')
			.trim();

	/** @param {string} nom @param {string} texte */
	function versNote(nom, texte) {
		let contenu = texte.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n');
		let titre = nomPropre(nom);
		const h = contenu.match(/^\s*#\s+(.+)\n?/);
		if (h) {
			titre = h[1].trim();
			contenu = contenu.slice(h[0].length).trimStart();
		}
		// Liens internes Notion : on garde seulement le texte
		contenu = contenu.replace(/\[([^\]]+)\]\((?!https?:)[^)]*\)/g, '$1');
		return { titre, contenu, fichier_nom: nom.split('/').pop() ?? nom };
	}

	const estTexte = (/** @type {string} */ nom) => /\.(md|markdown|txt)$/i.test(nom);

	/** Envoie un fichier dans le stockage et le rattache à une note @param {File} f @param {string} relationId */
	async function joindre(f, relationId) {
		const id = crypto.randomUUID();
		const chemin = `${client.espace_id}/${id}/${f.name.replace(/[^\w.\-]+/g, '_')}`;
		const envoi = await supabase.storage.from('fichiers').upload(chemin, f, { contentType: f.type || undefined });
		if (envoi.error) throw envoi.error;
		const { data, error } = await supabase
			.from('fichiers')
			.insert({ espace_id: client.espace_id, chemin, nom: f.name, taille: f.size, type: f.type || null, relation_id: relationId })
			.select()
			.single();
		if (error) throw error;
		fichiers = [...fichiers, data];
	}

	/** .md et export Notion : notes lisibles ; tout autre fichier (PDF, devis…) : pièce jointe d'une note @param {Event} e */
	async function importer(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const choisis = [...(input.files ?? [])];
		input.value = '';
		if (!choisis.length) return;
		lecture = true;
		await agir(async () => {
			/** @type {{ titre: string, contenu: string, fichier_nom: string }[]} */
			const textes = [];
			/** @type {File[]} */
			const joints = [];
			for (const f of choisis) {
				if (/\.zip$/i.test(f.name)) {
					const JSZip = (await import('jszip')).default;
					const avant = textes.length;
					/** @param {any} zip */
					const parcourir = async (zip) => {
						for (const ent of /** @type {any[]} */ (Object.values(zip.files))) {
							if (ent.dir) continue;
							if (/\.zip$/i.test(ent.name)) await parcourir(await JSZip.loadAsync(await ent.async('arraybuffer')));
							else if (estTexte(ent.name)) textes.push(versNote(ent.name, await ent.async('string')));
						}
					};
					await parcourir(await JSZip.loadAsync(f));
					if (textes.length === avant) joints.push(f);
				} else if (estTexte(f.name)) textes.push(versNote(f.name, await f.text()));
				else joints.push(f);
			}
			if (textes.length) {
				const { data, error } = await supabase
					.from('notes_relation')
					.insert(textes.map((n) => ({ ...n, espace_id: client.espace_id, client_id: client.id })))
					.select();
				if (error) throw error;
				notes = [...(data ?? []), ...notes];
			}
			for (const f of joints) {
				const { data, error } = await supabase
					.from('notes_relation')
					.insert({ titre: f.name.replace(/\.[^.]+$/, ''), contenu: '', fichier_nom: f.name, espace_id: client.espace_id, client_id: client.id })
					.select()
					.single();
				if (error) throw error;
				notes = [data, ...notes];
				await joindre(f, data.id);
			}
		});
		lecture = false;
	}

	/** Fichier joint à une note existante @param {Event} e */
	async function joindreA(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const choisis = [...(input.files ?? [])];
		input.value = '';
		const nid = cibleJointe;
		if (!nid || !choisis.length) return;
		lecture = true;
		await agir(async () => {
			for (const f of choisis) await joindre(f, nid);
		});
		lecture = false;
	}

	/** Ouverture d'une pièce jointe (fenêtre réservée pendant le clic : Safari) @param {any} f */
	function ouvrir(f) {
		const fenetre = window.open('about:blank', '_blank');
		agir(async () => {
			const { data, error } = await supabase.storage.from('fichiers').createSignedUrl(f.chemin, 300);
			if (error) {
				fenetre?.close();
				throw error;
			}
			if (fenetre) fenetre.location.href = data.signedUrl;
			else window.location.href = data.signedUrl;
		});
	}

	/** @param {any} f */
	async function retirerFichier(f) {
		if (!(await confirmer(`Supprimer « ${f.nom} » ?`))) return;
		agir(async () => {
			const { error } = await supabase.from('fichiers').update({ deleted_at: new Date().toISOString() }).eq('id', f.id);
			if (error) throw error;
			fichiers = fichiers.filter((x) => x.id !== f.id);
		});
	}

	function enregistrer() {
		const ed = edition;
		if (!ed || (!ed.titre.trim() && !ed.contenu.trim())) return;
		agir(async () => {
			const champsNote = { titre: ed.titre.trim(), contenu: ed.contenu };
			if (ed.id) {
				const { error } = await supabase.from('notes_relation').update(champsNote).eq('id', ed.id);
				if (error) throw error;
				notes = notes.map((n) => (n.id === ed.id ? { ...n, ...champsNote } : n));
			} else {
				const { data, error } = await supabase
					.from('notes_relation')
					.insert({ ...champsNote, espace_id: client.espace_id, client_id: client.id })
					.select()
					.single();
				if (error) throw error;
				notes = [data, ...notes];
			}
			edition = null;
		});
	}

	/** @param {any} n */
	async function supprimer(n) {
		if (!(await confirmer(`Supprimer « ${n.titre || 'cette note'} » ? Elle part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			const { error } = await supabase.from('notes_relation').update({ deleted_at: new Date().toISOString() }).eq('id', n.id);
			if (error) throw error;
			notes = notes.filter((x) => x.id !== n.id);
		});
	}

	/** Case cochée dans une note @param {any} n @param {Event} ev */
	function clicContenu(n, ev) {
		const cible = /** @type {HTMLElement} */ (ev.target);
		if (!(cible instanceof HTMLInputElement) || cible.dataset.case === undefined) return;
		const contenu = basculerCase(n.contenu, Number(cible.dataset.case), cible.checked);
		agir(async () => {
			const { error } = await supabase.from('notes_relation').update({ contenu }).eq('id', n.id);
			if (error) throw error;
			n.contenu = contenu;
		});
	}

	const date = (/** @type {string} */ d) => new Date(d).toLocaleDateString('fr-FR', { day: 'numeric', month: 'long', year: 'numeric' });
	const crayon = 'M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3';
</script>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

<section class="carte">
	<h2>Mission</h2>
	<div class="deux">
		{#each champs as c (c.id)}
			<ChampFiche champ={c} valeur={client[c.id]} onsave={(v) => onmaj(c.id, v)} />
		{/each}
	</div>
</section>

<div class="barre">
	<h2>Notes</h2>
	<div class="boutons">
		<button type="button" class="bouton secondaire" disabled={lecture} onclick={() => champFichier?.click()}>{lecture ? 'Envoi…' : 'Importer un fichier'}</button>
		<button type="button" class="bouton secondaire" onclick={() => (edition = { id: null, titre: '', contenu: '' })}>+ Note</button>
	</div>
	<input bind:this={champFichier} class="cache" type="file" multiple onchange={importer} />
	<input bind:this={champJointe} class="cache" type="file" multiple onchange={joindreA} />
</div>

{#if edition && !edition.id}
	{@render formulaire()}
{/if}

{#each notes as n (n.id)}
	<article class="carte note" class:surbrillance={surbrillance === n.id} id="relation-{n.id}">
		{#if edition?.id === n.id}
			{@render formulaire()}
		{:else}
			<header>
				<div>
					<h2>{n.titre || 'Note'}</h2>
					<small class="doux">{date(n.created_at)}{n.fichier_nom ? ` · ${n.fichier_nom}` : ''}</small>
				</div>
				<div class="actions">
					<button type="button" class="icone" aria-label="Joindre un fichier" title="Joindre un fichier" onclick={() => ((cibleJointe = n.id), champJointe?.click())}>
						<svg viewBox="0 0 24 24" width="17" height="17" aria-hidden="true"><path d="M20 11.5l-7.8 7.8a5 5 0 0 1-7.1-7.1l8.5-8.5a3.3 3.3 0 0 1 4.7 4.7l-8.5 8.5a1.7 1.7 0 0 1-2.4-2.4l7.8-7.8" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
					</button>
					<button type="button" class="icone" aria-label="Modifier la note" title="Modifier" onclick={() => (edition = { id: n.id, titre: n.titre, contenu: n.contenu })}>
						<svg viewBox="0 0 24 24" width="17" height="17" aria-hidden="true"><path d={crayon} fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
					</button>
					<button type="button" class="icone" aria-label="Supprimer la note" title="Supprimer" onclick={() => supprimer(n)}>
						<svg viewBox="0 0 24 24" width="17" height="17" aria-hidden="true"><path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
					</button>
				</div>
			</header>
			{#if fichiersDe(n.id).length}
				<ul class="joints">
					{#each fichiersDe(n.id) as f (f.id)}
						<li>
							<button type="button" class="joint" title={f.nom} onclick={() => ouvrir(f)}>{f.nom}</button>
							<button type="button" class="icone" aria-label="Supprimer {f.nom}" title="Supprimer" onclick={() => retirerFichier(f)}>×</button>
						</li>
					{/each}
				</ul>
			{/if}
			{#if n.contenu?.trim()}
				<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
				<div class="contenu-md" onclick={(ev) => clicContenu(n, ev)}>{@html versHTML(n.contenu)}</div>
			{/if}
		{/if}
	</article>
{:else}
	{#if charge && !edition}<p class="doux">Aucune note.</p>{/if}
{/each}

{#snippet formulaire()}
	{#if edition}
		<form
			class="carte edition"
			onsubmit={(e) => {
				e.preventDefault();
				enregistrer();
			}}
		>
			<label for="rel-titre">Titre</label>
			<input id="rel-titre" type="text" bind:value={edition.titre} />
			<label for="rel-contenu">Contenu</label>
			<textarea id="rel-contenu" rows="14" bind:value={edition.contenu}></textarea>
			<div class="pied">
				<button type="button" class="lien" onclick={() => (edition = null)}>Annuler</button>
				<button type="submit" class="bouton">Enregistrer</button>
			</div>
		</form>
	{/if}
{/snippet}

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		min-width: 0;
	}
	.carte h2 {
		margin-top: 0;
	}
	.deux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0 1rem;
	}
	.barre {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		justify-content: space-between;
		gap: 0.75rem;
		margin: 1.5rem 0 0.75rem;
	}
	.barre h2 {
		margin: 0;
	}
	.boutons {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
	.cache {
		display: none;
	}
	.note {
		margin-bottom: 1rem;
		scroll-margin-top: 1rem;
		transition: box-shadow 0.4s;
	}
	.note.surbrillance {
		box-shadow: 0 0 0 3px var(--citron);
	}
	header {
		display: flex;
		justify-content: space-between;
		align-items: flex-start;
		gap: 0.75rem;
	}
	header h2 {
		margin: 0 0 0.2rem;
	}
	.actions {
		display: flex;
		gap: 0.25rem;
		flex: none;
	}
	.icone {
		background: none;
		border: 0;
		padding: 0.3rem;
		cursor: pointer;
		color: var(--texte-doux);
		border-radius: var(--rayon-champ);
	}
	.icone:hover {
		color: var(--texte);
		background: var(--accent-clair);
	}
	.edition {
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
		margin-bottom: 1rem;
	}
	.note .edition {
		margin: 0;
		padding: 0;
		border: 0;
		box-shadow: none;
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
		margin-top: 0.75rem;
	}
	.joints {
		list-style: none;
		padding: 0;
		margin: 0.75rem 0 0;
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
	.joints li {
		display: flex;
		align-items: center;
		gap: 0.15rem;
		background: var(--accent-clair);
		border: 1px solid var(--citron);
		border-radius: 999px;
		padding: 0.1rem 0.3rem 0.1rem 0.8rem;
		max-width: 100%;
	}
	.joint {
		background: none;
		border: 0;
		padding: 0.25rem 0;
		font: inherit;
		color: var(--texte);
		cursor: pointer;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.joint:hover {
		text-decoration: underline;
	}
	.contenu-md {
		margin-top: 0.75rem;
		overflow-wrap: anywhere;
	}
	.contenu-md :global(h2),
	.contenu-md :global(h3),
	.contenu-md :global(h4) {
		margin: 1.1rem 0 0.4rem;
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
		vertical-align: top;
	}
	.contenu-md :global(th) {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
</style>
