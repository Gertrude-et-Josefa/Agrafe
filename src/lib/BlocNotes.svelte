<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { imagesCollees } from '#lib/imagesCollees.js';
	import { fichiersDuSuivi, adresseImage, ouvrirPieceJointe } from '#lib/suivi.svelte.js';

	/**
	 * Notes d'une tâche ou d'une chose à faire : on saisit en haut, les notes déposées
	 * s'affichent en dessous, la plus récente d'abord, avec l'heure et la date.
	 * @type {{
	 *   id: string,
	 *   cleBrouillon: string,
	 *   noteFiche?: string | null,
	 *   notes: any[],
	 *   avecType?: boolean,
	 *   ondeposer: (texte: string, type: 'note' | 'message', images: File[]) => Promise<any>,
	 *   onmodifierFiche: (v: string | null) => Promise<any>,
	 *   onmodifierNote: (n: any, v: string) => Promise<any>,
	 *   onsupprimerNote: (n: any) => Promise<any>,
	 *   oncoller?: (e: ClipboardEvent) => void
	 * }}
	 */
	let { id, cleBrouillon, noteFiche = null, notes, avecType = false, ondeposer, onmodifierFiche, onmodifierNote, onsupprimerNote, oncoller = undefined } = $props();

	/** @type {string | null} 'fiche' ou id d'une note */
	let enEdition = $state(null);
	let texteEdition = $state('');
	let nouvelleNote = $state('');
	/** @type {'note' | 'message'} */
	let typeNote = $state('note');
	let envoi = $state(false);

	// Images à joindre à la prochaine note (collées, glissées ou choisies)
	/** @type {{ fichier: File, apercu: string }[]} */
	let images = $state([]);
	/** @param {File[]} liste */
	function ajouterImages(liste) {
		images = [...images, ...liste.filter((f) => f.type.startsWith('image/')).map((f) => ({ fichier: f, apercu: URL.createObjectURL(f) }))];
	}
	/** @param {number} i */
	function retirerImage(i) {
		URL.revokeObjectURL(images[i].apercu);
		images = images.filter((_, j) => j !== i);
	}
	/** @param {ClipboardEvent} e */
	function coller(e) {
		const liste = imagesCollees(e);
		if (liste.length) {
			e.preventDefault();
			ajouterImages(liste);
		} else oncoller?.(e);
	}
	/** @param {DragEvent} e */
	function deposerGlisse(e) {
		const liste = [...(e.dataTransfer?.files ?? [])].filter((f) => f.type.startsWith('image/'));
		if (!liste.length) return;
		e.preventDefault();
		ajouterImages(liste);
	}
	/** @param {any} n */
	const imagesDe = (n) => (n ? fichiersDuSuivi(n.id).filter((f) => (f.type ?? '').startsWith('image/')) : []);

	// brouillon conservé si on ferme le panneau avant de déposer
	$effect(() => {
		const cle = cleBrouillon;
		try {
			nouvelleNote = localStorage.getItem(cle) ?? '';
		} catch {
			nouvelleNote = '';
		}
		enEdition = null;
	});
	/** @param {string} v */
	function saisir(v) {
		nouvelleNote = v;
		try {
			if (v.trim()) localStorage.setItem(cleBrouillon, v);
			else localStorage.removeItem(cleBrouillon);
		} catch {
			/* stockage indisponible */
		}
	}
	export async function deposer() {
		const texte = nouvelleNote.trim();
		if ((!texte && !images.length) || envoi) return;
		envoi = true;
		try {
			await ondeposer(texte, avecType ? typeNote : 'note', images.map((x) => x.fichier));
			saisir('');
			for (const x of images) URL.revokeObjectURL(x.apercu);
			images = [];
		} finally {
			envoi = false;
		}
	}
	/** @param {any} n note déposée, ou null pour la note de la fiche */
	async function valider(n) {
		const v = texteEdition.trim();
		if (n) await onmodifierNote(n, v);
		else await onmodifierFiche(v || null);
		enEdition = null;
	}
	/** @param {any} n */
	async function supprimer(n) {
		if (!(await confirmer('Supprimer cette note ?'))) return;
		if (n) await onsupprimerNote(n);
		else await onmodifierFiche(null);
	}

	const quand = (/** @type {string} */ iso) => {
		const d = new Date(iso);
		return `${d.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' })} · ${d.toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit', year: d.getFullYear() === new Date().getFullYear() ? undefined : '2-digit' })}`;
	};
	const elements = $derived([
		...[...notes].sort((a, b) => b.created_at.localeCompare(a.created_at)).map((n) => ({ cle: n.id, n, texte: n.texte, quand: quand(n.created_at), message: n.type === 'message' })),
		...(noteFiche ? [{ cle: 'fiche', n: null, texte: noteFiche, quand: '', message: false }] : [])
	]);
</script>

{#if avecType}
	<div class="type-note" role="tablist" aria-label="Type">
		<button type="button" role="tab" aria-selected={typeNote === 'note'} onclick={() => (typeNote = 'note')}>Note privée</button>
		<button type="button" role="tab" aria-selected={typeNote === 'message'} onclick={() => (typeNote = 'message')}>Message au client</button>
	</div>
{/if}
<form class="nouvelle-note" onsubmit={(ev) => (ev.preventDefault(), deposer())}>
	<textarea
		{id}
		rows="3"
		value={nouvelleNote}
		onpaste={coller}
		ondragover={(ev) => ev.dataTransfer?.types.includes('Files') && ev.preventDefault()}
		ondrop={deposerGlisse}
		oninput={(ev) => saisir(ev.currentTarget.value)}
		onkeydown={(ev) => ev.key === 'Enter' && (ev.metaKey || ev.ctrlKey) && (ev.preventDefault(), deposer())}
	></textarea>
	{#if images.length}
		<div class="vignettes">
			{#each images as x, i (x.apercu)}
				<span class="vignette">
					<img src={x.apercu} alt={x.fichier.name} />
					<button type="button" class="retirer" aria-label="Retirer l'image" title="Retirer" onclick={() => retirerImage(i)}>×</button>
				</span>
			{/each}
		</div>
	{/if}
	<div class="boutons-note">
		<label class="joindre" title="Ajouter une image">
			<input type="file" accept="image/*" multiple class="visuellement-cache" onchange={(ev) => (ajouterImages([...(ev.currentTarget.files ?? [])]), (ev.currentTarget.value = ''))} />
			<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2" fill="none" stroke="currentColor" stroke-width="1.8" /><circle cx="9" cy="10" r="1.8" fill="none" stroke="currentColor" stroke-width="1.6" /><path d="M4 17l5-4 4 3 3-2 4 3" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" /></svg>
			<span class="visuellement-cache">Ajouter une image</span>
		</label>
		<button type="submit" class="bouton" disabled={envoi || (!nouvelleNote.trim() && !images.length)}>Déposer</button>
	</div>
</form>

{#if elements.length}
	<ul class="notes-suivi">
		{#each elements as item (item.cle)}
			<li>
				{#if enEdition === item.cle}
					<form class="edition-note" onsubmit={(ev) => (ev.preventDefault(), valider(item.n))}>
						<label for="ed-{item.cle}" class="visuellement-cache">Texte de la note</label>
						<!-- svelte-ignore a11y_autofocus -->
						<textarea id="ed-{item.cle}" rows="4" bind:value={texteEdition} autofocus onkeydown={(ev) => ev.key === 'Escape' && (enEdition = null)}></textarea>
						<div class="edition-boutons">
							<button type="button" class="lien" onclick={() => (enEdition = null)}>Annuler</button>
							<button type="submit" class="bouton" disabled={!!item.n && !texteEdition.trim()}>Enregistrer</button>
						</div>
					</form>
				{:else}
					<span class="texte-note">
						{#if item.quand}<small class="quand">{item.quand}{item.message ? ' · message au client' : ''}</small>{/if}
						{item.texte}
						{#if imagesDe(item.n).length}
							<span class="vignettes">
								{#each imagesDe(item.n) as f (f.id)}
									<button type="button" class="vignette" title={f.nom} onclick={() => ouvrirPieceJointe(f)}>
										{#await adresseImage(f) then url}<img src={url} alt={f.nom} />{/await}
									</button>
								{/each}
							</span>
						{/if}
					</span>
					<span class="actions-note">
						<button type="button" class="icone" aria-label="Modifier la note" title="Modifier" onclick={() => ((enEdition = item.cle), (texteEdition = item.texte))}>
							<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM13.5 6.5l4 4" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
						</button>
						<button type="button" class="icone" aria-label="Supprimer la note" title="Supprimer" onclick={() => supprimer(item.n)}>
							<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
						</button>
					</span>
				{/if}
			</li>
		{/each}
	</ul>
{/if}

<style>
	.boutons-note {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 0.5rem;
	}
	.joindre {
		display: grid;
		place-items: center;
		width: 2.4rem;
		height: 2.4rem;
		border-radius: var(--rayon-champ);
		color: var(--texte-doux);
		cursor: pointer;
	}
	.joindre:hover {
		background: var(--gris-bleute);
		color: var(--petrole);
	}
	.vignettes {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		margin-top: 0.4rem;
	}
	.vignette {
		position: relative;
		display: block;
		width: 4.5rem;
		height: 4.5rem;
		padding: 0;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		overflow: hidden;
		background: var(--carte);
		cursor: pointer;
	}
	.vignette img {
		width: 100%;
		height: 100%;
		object-fit: cover;
		display: block;
	}
	.retirer {
		position: absolute;
		top: 0.15rem;
		right: 0.15rem;
		width: 1.3rem;
		height: 1.3rem;
		border: 0;
		border-radius: 50%;
		background: var(--petrole);
		color: var(--carte);
		line-height: 1;
		cursor: pointer;
	}
	.notes-suivi {
		list-style: none;
		margin: 0.4rem 0 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
	}
	.notes-suivi li {
		display: flex;
		align-items: flex-start;
		gap: 0.4rem;
		padding: 0.4rem 0.4rem 0.4rem 0.6rem;
		border-radius: var(--rayon-champ);
		background: var(--gris-bleute);
	}
	.texte-note {
		flex: 1;
		min-width: 0;
		white-space: pre-line;
		overflow-wrap: anywhere;
	}
	.quand {
		display: block;
		color: var(--texte-doux);
		font-size: 0.8rem;
		margin-bottom: 0.1rem;
	}
	.actions-note {
		flex: none;
		display: flex;
		gap: 0.1rem;
	}
	.actions-note .icone {
		border: none;
		background: none;
		padding: 0.2rem;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.actions-note .icone:hover {
		color: var(--petrole);
	}
	.edition-note {
		flex: 1;
		align-self: stretch;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.edition-note textarea,
	.nouvelle-note textarea {
		width: 100%;
		align-self: stretch;
	}
	.edition-boutons {
		display: flex;
		justify-content: flex-end;
		align-items: center;
		gap: 0.75rem;
	}
	.type-note {
		display: inline-flex;
		gap: 0.25rem;
		padding: 0.2rem;
		border-radius: 999px;
		background: var(--gris-bleute);
	}
	.type-note button {
		font: inherit;
		font-size: 0.85rem;
		border: 0;
		border-radius: 999px;
		padding: 0.3rem 0.8rem;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.type-note button[aria-selected='true'] {
		background: var(--carte);
		color: var(--petrole);
		font-weight: 600;
		box-shadow: 0 1px 3px rgb(3 45 50 / 0.12);
	}
	.nouvelle-note {
		align-self: stretch;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.nouvelle-note .bouton {
		align-self: flex-end;
	}
</style>
