<script>
	import { imagesCollees } from '#lib/imagesCollees.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { messageErreur } from '#lib/erreurs.js';
	import { hm, versChampJour } from '#lib/duree.js';
	import { ref, nomClient, clientsActifs } from '#lib/referentiel.svelte.js';
	import { taches, libelleTache, estFaite } from '#lib/taches.svelte.js';
	import { deposer, dureeMentionnee, ajouterTempsDepuisNote } from '#lib/suivi.svelte.js';
	import AjoutLien from '#lib/AjoutLien.svelte';
	import LiensAffiches from '#lib/LiensAffiches.svelte';

	/**
	 * Saisie d'une note privée ou d'un message au client.
	 * « / » en début de mot relie la note à une tâche, « // » crée une chose à faire.
	 * Sans entreprise fixée, un choix d'entreprise apparaît (note rapide).
	 * @type {{ entrepriseId?: string | null, compact?: boolean, ondepose?: () => void }}
	 */
	let { entrepriseId = null, compact = false, ondepose = () => {} } = $props();

	let mode = $state(/** @type {'note' | 'message'} */ ('note'));
	let texte = $state('');
	let date = $state(versChampJour(new Date()));
	let whatsapp = $state(false);
	/** @type {File[]} */
	let fichiers = $state([]);
	/** @type {{ nom: string, url: string, source: string, dossier: boolean }[]} */
	let liensJoints = $state([]);
	let ajoutLien = $state(false);
	/** @type {{ id?: string, nouvelle?: string, libelle: string } | null} */
	let tache = $state(null);
	// svelte-ignore state_referenced_locally
	let choixEntreprise = $state(entrepriseId ?? '');
	let erreur = $state('');
	let envoi = $state(false);
	/** @type {{ e: any, minutes: number } | null} */
	let propositionTemps = $state(null);
	/** @type {HTMLTextAreaElement | undefined} */
	let champ = $state();
	/** @type {HTMLInputElement | undefined} */
	let champFichier = $state();
	const ent = $derived(entrepriseId ?? choixEntreprise);

	// ------------------------------------------------ brouillon : gardé si on quitte avant de déposer
	// svelte-ignore state_referenced_locally
	const entrepriseFixe = entrepriseId;
	const cleBrouillon = `agrafe-brouillon-${entrepriseFixe ?? 'rapide'}`;
	try {
		const b = JSON.parse(localStorage.getItem(cleBrouillon) ?? 'null');
		if (b) {
			texte = b.texte ?? '';
			mode = b.mode === 'message' ? 'message' : 'note';
			tache = b.tache ?? null;
			if (!entrepriseFixe && b.ent) choixEntreprise = b.ent;
		}
	} catch {
		/* rien à reprendre */
	}
	$effect(() => {
		const b = { texte, mode, tache, ent: choixEntreprise };
		try {
			if (b.texte.trim() || b.tache) localStorage.setItem(cleBrouillon, JSON.stringify(b));
			else localStorage.removeItem(cleBrouillon);
		} catch {
			/* stockage indisponible */
		}
	});

	// Aperçu des images jointes
	/** @type {WeakMap<File, string>} */
	const apercus = new WeakMap();
	/** @param {File} f */
	function apercu(f) {
		if (!f.type.startsWith('image/')) return '';
		let u = apercus.get(f);
		if (!u) {
			u = URL.createObjectURL(f);
			apercus.set(f, u);
		}
		return u;
	}
	const uid = $props.id();

	const entreprises = $derived.by(() => {
		const actifs = new Set(clientsActifs().map((c) => c.id));
		return ref.entreprises
			.filter((e) => !e.archived_at && actifs.has(e.client_id))
			.map((e) => ({ id: e.id, libelle: e.nom === nomClient(e.client_id) ? e.nom : `${nomClient(e.client_id)} · ${e.nom}` }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'));
	});

	// ------------------------------------------------ « / » : choix d'une tâche
	/** @type {{ debut: number, fin: number, requete: string } | null} */
	let jeton = $state(null);
	let surligne = $state(0);
	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

	function reperer() {
		const fin = champ?.selectionStart ?? texte.length;
		const avant = texte.slice(0, fin);
		const m = avant.match(/(^|\s)\/([^/\n]{0,40})$/);
		// « /- » : case à cocher, pas une tâche
		if (!m || m[2].startsWith('-') || avant.endsWith('//') || /(^|\s)\/\/[^\n]*$/.test(avant)) {
			jeton = null;
			return;
		}
		jeton = { debut: fin - m[2].length - 1, fin, requete: m[2] };
		surligne = 0;
	}

	const propositions = $derived.by(() => {
		if (!jeton || !ent) return [];
		const q = sansAccent(jeton.requete.trim());
		const liste = taches.liste
			.filter((t) => t.entreprise_id === ent && !estFaite(t) && !t.deleted_at)
			.sort((a, b) => (a.echeance ?? '9').localeCompare(b.echeance ?? '9'))
			.map((t) => ({ id: t.id, libelle: t.complement ? `${libelleTache(t)} ${t.complement}` : libelleTache(t), echeance: t.echeance }))
			.filter((t) => !q || sansAccent(t.libelle).includes(q))
			.slice(0, 6);
		/** @type {{ id?: string, nouvelle?: string, libelle: string, echeance?: string | null }[]} */
		const res = [...liste];
		const nom = jeton.requete.trim();
		if (nom && !liste.some((t) => sansAccent(t.libelle) === q)) res.push({ nouvelle: nom, libelle: `+ Nouvelle tâche « ${nom} »` });
		return res;
	});

	/** @param {{ id?: string, nouvelle?: string, libelle: string }} p */
	function choisir(p) {
		if (!jeton) return;
		texte = (texte.slice(0, jeton.debut) + texte.slice(jeton.fin)).replace(/ {2,}/g, ' ');
		tache = p.nouvelle ? { nouvelle: p.nouvelle, libelle: p.nouvelle } : { id: p.id, libelle: p.libelle };
		const pos = jeton.debut;
		jeton = null;
		queueMicrotask(() => champ?.setSelectionRange(pos, pos));
		champ?.focus();
	}

	/** Image collée (capture d'écran…) : ajoutée aux pièces jointes @param {ClipboardEvent} e */
	function coller(e) {
		const images = imagesCollees(e);
		if (!images.length) return;
		e.preventDefault();
		fichiers = [...fichiers, ...images];
	}

	/** @param {KeyboardEvent} e */
	function touche(e) {
		if (!propositions.length) return;
		if (e.key === 'ArrowDown') {
			e.preventDefault();
			surligne = (surligne + 1) % propositions.length;
		} else if (e.key === 'ArrowUp') {
			e.preventDefault();
			surligne = (surligne - 1 + propositions.length) % propositions.length;
		} else if (e.key === 'Enter' || e.key === 'Tab') {
			e.preventDefault();
			choisir(propositions[surligne]);
		} else if (e.key === 'Escape') jeton = null;
	}

	const echeanceCourte = (/** @type {string | null | undefined} */ d) => (d ? new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) : '');

	// ------------------------------------------------ envoi
	async function envoyer() {
		if (!ent || envoi) return;
		if (!texte.trim() && !fichiers.length && !liensJoints.length && !tache) return;
		envoi = true;
		erreur = '';
		// Safari n'ouvre une fenêtre que pendant le clic : on la réserve tout de suite, WhatsApp s'y chargera après l'enregistrement
		const fenetre = mode === 'message' && whatsapp ? window.open('about:blank', '_blank') : null;
		try {
			const { principale, note } = await deposer({ entrepriseId: ent, type: mode, texte, date, tache, fichiers, liens: liensJoints, whatsapp: mode === 'message' && whatsapp, fenetre });
			const minutes = principale && note ? dureeMentionnee(note) : null;
			propositionTemps = minutes ? { e: principale, minutes } : null;
			texte = '';
			fichiers = [];
			liensJoints = [];
			ajoutLien = false;
			tache = null;
			whatsapp = false;
			ondepose();
		} catch (e) {
			if (fenetre && !fenetre.closed) fenetre.close();
			erreur = messageErreur(e);
		} finally {
			envoi = false;
		}
	}

	async function ajouterTemps() {
		if (!propositionTemps) return;
		try {
			await ajouterTempsDepuisNote(propositionTemps.e, propositionTemps.minutes);
			propositionTemps = null;
		} catch (e) {
			erreur = messageErreur(e);
		}
	}
</script>

<form
	class="composeur"
	class:compact
	onsubmit={(e) => (e.preventDefault(), envoyer())}
	onpaste={coller}
	ondragover={(e) => e.preventDefault()}
	ondrop={(e) => {
		const f = [...(e.dataTransfer?.files ?? [])];
		if (f.length) {
			e.preventDefault();
			fichiers = [...fichiers, ...f];
		}
	}}
>
	{#if !entrepriseId}
		<label for="{uid}-ent">Entreprise</label>
		<ChoixCreation id="{uid}-ent" bind:value={choixEntreprise} vide="Entreprise" options={entreprises} />
	{/if}

	<div class="segments" role="radiogroup" aria-label="Type">
		<button type="button" role="radio" aria-checked={mode === 'note'} onclick={() => (mode = 'note')}>{compact ? 'Note' : 'Note privée'}</button>
		<button type="button" role="radio" aria-checked={mode === 'message'} onclick={() => (mode = 'message')}>{compact ? 'Message' : 'Message au client'}</button>
	</div>

	<div class="zone">
		<label for="{uid}-texte" class="visuellement-cache">{mode === 'note' ? 'Note' : 'Message'}</label>
		<textarea
			id="{uid}-texte"
			rows={compact ? 4 : 3}
			bind:this={champ}
			bind:value={texte}
			oninput={reperer}
			onclick={reperer}
			onkeydown={touche}
			onkeyup={(e) => e.key.startsWith('Arrow') || reperer()}
			onblur={() => setTimeout(() => (jeton = null), 150)}
			role="combobox"
			aria-expanded={propositions.length > 0}
			aria-controls="{uid}-taches"
			aria-autocomplete="list"
		></textarea>
		{#if propositions.length}
			<ul id="{uid}-taches" role="listbox" aria-label="Tâches">
				{#each propositions as p, i (p.id ?? p.libelle)}
					<li role="option" aria-selected={i === surligne}>
						<button type="button" onmousedown={(e) => e.preventDefault()} onclick={() => choisir(p)}>
							<span>{p.libelle}</span><small>{echeanceCourte(p.echeance)}</small>
						</button>
					</li>
				{/each}
			</ul>
		{/if}
	</div>

	{#if ajoutLien}
		<AjoutLien onajout={(l) => { liensJoints = [...liensJoints, ...l]; ajoutLien = false; }} onannuler={() => (ajoutLien = false)} />
	{/if}
	{#if liensJoints.length}
		<div><LiensAffiches liste={liensJoints} onretirer={(l) => (liensJoints = liensJoints.filter((x) => x !== l))} /></div>
	{/if}

	{#if tache || fichiers.length}
		<div class="pastilles">
			{#if tache}<span class="pastille">{tache.libelle}<button type="button" aria-label="Retirer la tâche" onclick={() => (tache = null)}>×</button></span>{/if}
			{#each fichiers as f, i (f.name + i)}
				{#if apercu(f)}
					<span class="vignette"><img src={apercu(f)} alt={f.name} /><button type="button" aria-label="Retirer {f.name}" onclick={() => (fichiers = fichiers.filter((_, j) => j !== i))}>×</button></span>
				{:else}
				<span class="pastille">{f.name}<button type="button" aria-label="Retirer {f.name}" onclick={() => (fichiers = fichiers.filter((_, j) => j !== i))}>×</button></span>
				{/if}
			{/each}
		</div>
	{/if}

	<div class="bas">
		<div class="outils">
			<input bind:this={champFichier} type="file" multiple class="visuellement-cache" tabindex="-1" aria-hidden="true" onchange={(e) => { fichiers = [...fichiers, ...(/** @type {HTMLInputElement} */ (e.currentTarget).files ?? [])]; /** @type {HTMLInputElement} */ (e.currentTarget).value = ''; }} />
			<button type="button" class="icone" aria-label="Joindre un fichier" title="Joindre un fichier" onclick={() => champFichier?.click()}>
				<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><path d="M20 11.5l-8.2 8.2a5 5 0 0 1-7.1-7.1l8.5-8.5a3.3 3.3 0 0 1 4.7 4.7l-8.4 8.4a1.7 1.7 0 0 1-2.4-2.4l7.7-7.7" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
			</button>
			<button type="button" class="icone" aria-label="Joindre un lien" title="Joindre un lien (Drive, Excel…)" aria-expanded={ajoutLien} onclick={() => (ajoutLien = !ajoutLien)}>
				<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><path d="M10 14a4 4 0 0 0 6 0l3-3a4 4 0 0 0-6-6l-1 1M14 10a4 4 0 0 0-6 0l-3 3a4 4 0 0 0 6 6l1-1" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" /></svg>
			</button>
			{#if !compact}
				<label for="{uid}-date" class="visuellement-cache">Date</label>
				<input id="{uid}-date" class="date" type="date" bind:value={date} />
			{/if}
		</div>
		<div class="outils">
			{#if mode === 'message'}
				<label class="case"><input type="checkbox" bind:checked={whatsapp} /> Aussi par WhatsApp</label>
			{/if}
			<button type="submit" class="bouton" disabled={envoi || !ent || (!texte.trim() && !fichiers.length && !liensJoints.length && !tache)}>{mode === 'message' ? 'Envoyer' : 'Déposer'}</button>
		</div>
	</div>
	<p class="raccourcis"><span><kbd>/</kbd> rattacher à une tâche</span><span><kbd>//</kbd> chose à faire</span><span><kbd>/-</kbd> case à cocher de la tâche</span></p>

	{#if propositionTemps}
		<div class="temps" role="status">
			<button type="button" class="bouton secondaire" onclick={ajouterTemps}>Ajouter {hm(propositionTemps.minutes)} en temps</button>
			<button type="button" class="lien" aria-label="Ne pas ajouter" onclick={() => (propositionTemps = null)}>×</button>
		</div>
	{/if}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
</form>

<style>
	.raccourcis {
		margin: 0;
		display: flex;
		flex-wrap: wrap;
		gap: 0.3rem 1rem;
		font-size: 0.78rem;
		color: var(--texte-doux);
	}
	.raccourcis kbd {
		font-family: inherit;
		font-weight: 700;
		font-size: 0.75rem;
		padding: 0.05rem 0.35rem;
		margin-right: 0.15rem;
		border-radius: 4px;
		border: 1px solid var(--bord);
		background: var(--gris-bleute);
		color: var(--petrole);
	}
	.vignette {
		position: relative;
		display: inline-block;
	}
	.vignette img {
		display: block;
		height: 72px;
		max-width: 160px;
		object-fit: cover;
		border-radius: var(--rayon-champ);
		border: 1px solid var(--bord);
	}
	.vignette button {
		position: absolute;
		top: -0.45rem;
		right: -0.45rem;
		width: 1.4rem;
		height: 1.4rem;
		border-radius: 50%;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		font: inherit;
		line-height: 1;
		cursor: pointer;
	}
	.composeur {
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
	}
	.composeur > label {
		margin: 0;
	}
	.segments {
		display: inline-flex;
		align-self: flex-start;
		background: var(--gris-bleute);
		border-radius: var(--rayon);
		padding: 0.25rem;
	}
	.segments button {
		font: inherit;
		padding: 0.45rem 0.9rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.segments button[aria-checked='true'] {
		background: var(--carte);
		color: var(--petrole);
		font-weight: 600;
	}
	.zone {
		position: relative;
	}
	textarea {
		width: 100%;
		box-sizing: border-box;
		resize: vertical;
	}
	[role='listbox'] {
		position: absolute;
		left: 0.5rem;
		top: calc(100% - 0.5rem);
		z-index: 20;
		list-style: none;
		margin: 0;
		padding: 0.35rem;
		width: min(320px, calc(100% - 1rem));
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: var(--ombre);
	}
	[role='listbox'] button {
		width: 100%;
		display: flex;
		justify-content: space-between;
		gap: 0.5rem;
		font: inherit;
		text-align: left;
		padding: 0.5rem 0.6rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
	}
	[aria-selected='true'] button {
		background: var(--accent-clair);
	}
	small {
		color: var(--texte-doux);
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
	}
	.pastille {
		display: inline-flex;
		align-items: center;
		gap: 0.3rem;
		padding: 0.25rem 0.4rem 0.25rem 0.75rem;
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
		font-size: 0.9rem;
		max-width: 100%;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.pastille button {
		border: 0;
		background: transparent;
		font-size: 1.1rem;
		line-height: 1;
		cursor: pointer;
		color: inherit;
	}
	.bas {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.6rem;
	}
	.outils {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.6rem;
	}
	.icone {
		width: 2.5rem;
		height: 2.5rem;
		display: grid;
		place-items: center;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.date {
		width: auto;
	}
	.case {
		display: inline-flex;
		align-items: center;
		gap: 0.5rem;
		font-weight: 400;
		margin: 0;
	}
	.case input {
		width: 1.15rem;
		height: 1.15rem;
	}
	.temps {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}
</style>
