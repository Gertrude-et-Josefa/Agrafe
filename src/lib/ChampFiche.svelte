<script>
	import { optionsDe, libelleOption } from '#lib/fiches.svelte.js';

	/**
	 * Un champ de fiche, selon son type, avec le bouton copier en bout de champ
	 * (et l'enveloppe pour un e-mail). Vide, il affiche la valeur héritée (du client).
	 * @type {{ champ: { id: string, nom: string, type: string }, valeur: any, herite?: string | null, onsave: (v: any) => void, onsaisie?: (texte: string) => void }}
	 */
	let { champ, valeur, herite = null, onsave, onsaisie } = $props();

	const id = $derived(`champ-${champ.id}`);
	/** @param {any} v */
	const normaliser = (v) => (champ.type === 'choix_multiples' ? (Array.isArray(v) ? [...v] : []) : (v ?? ''));
	let local = $state(normaliser(valeur));
	$effect(() => {
		local = normaliser(valeur);
	});

	const typeInput = $derived(
		{ telephone: 'tel', email: 'email', lien: 'url', nombre: 'number', date: 'date' }[champ.type] ?? 'text'
	);
	// Choix proposés : les actifs, plus celui déjà retenu s'il a été archivé
	const options = $derived(optionsDe(champ.id, true).filter((o) => !o.archived_at || o.id === local || (Array.isArray(local) && local.includes(o.id))));

	const texteACopier = $derived(
		champ.type === 'liste'
			? libelleOption(local || null)
			: champ.type === 'choix_multiples'
				? /** @type {string[]} */ (local).map((x) => libelleOption(x)).join(', ')
				: String(local || herite || '')
	);
	const vide = $derived(champ.type === 'choix_multiples' ? !local.length : local === '' || local === null);

	let copie = $state(false);

	// Lien rempli : affiché comme un lien cliquable, crayon pour le modifier
	let edition = $state(false);
	const lienCliquable = $derived(champ.type === 'lien' && !!texteACopier && !edition);
	const lienCourt = $derived(String(texteACopier).replace(/^https?:\/\/(www\.)?/, '').replace(/\/$/, ''));
	/** @param {HTMLInputElement} el */
	const focaliser = (el) => {
		if (edition) el.focus();
	};
	async function copier() {
		if (!texteACopier) return;
		try {
			await navigator.clipboard.writeText(texteACopier);
			copie = true;
			setTimeout(() => (copie = false), 1500);
		} catch {
			// presse-papiers refusé : rien à faire
		}
	}

	function sauver() {
		const v = champ.type === 'nombre' && local !== '' ? Number(local) : local;
		if (JSON.stringify(v ?? '') === JSON.stringify(valeur ?? (champ.type === 'choix_multiples' ? [] : ''))) return;
		onsave(v);
	}

	/** @param {string} o */
	function basculer(o) {
		local = local.includes(o) ? local.filter((/** @type {string} */ x) => x !== o) : [...local, o];
		sauver();
	}
</script>

<div class="champ">
	{#if champ.type === 'choix_multiples'}
		<span class="libelle" id="{id}-l">{champ.nom}</span>
		<div class="pastilles" role="group" aria-labelledby="{id}-l">
			{#each options as o (o.id)}
				<button type="button" class:on={local.includes(o.id)} aria-pressed={local.includes(o.id)} onclick={() => basculer(o.id)}>{o.libelle}</button>
			{/each}
		</div>
	{:else}
		<label for={id}>{champ.nom}</label>
		<span class="zone" class:deux={champ.type === 'email' || champ.type === 'lien' || champ.type === 'telephone'}>
			{#if lienCliquable}
				<a {id} class="lien-champ" href={texteACopier} target="_blank" rel="noopener noreferrer">{lienCourt}</a>
			{:else if champ.type === 'texte_long'}
				<textarea {id} rows="3" bind:value={local} onchange={sauver} placeholder={herite ?? ''} class:herite={vide && herite}></textarea>
			{:else if champ.type === 'liste'}
				<select {id} bind:value={local} onchange={sauver}>
					<option value=""></option>
					{#each options as o (o.id)}<option value={o.id}>{o.libelle}</option>{/each}
				</select>
			{:else}
				<input
					{id}
					type={typeInput}
					inputmode={champ.type === 'nombre' ? 'decimal' : undefined}
					step={champ.type === 'nombre' ? 'any' : undefined}
					bind:value={local}
					onchange={sauver}
					oninput={() => onsaisie?.(String(local ?? ''))}
					placeholder={herite ?? ''}
					class:herite={vide && herite}
					title={vide && herite ? 'Repris de la fiche client' : undefined}
					onblur={() => (edition = false)}
					use:focaliser
				/>
			{/if}
			{#if champ.type === 'email' && texteACopier}
				<a class="icone mail" href="mailto:{texteACopier}" aria-label="Écrire un e-mail" title="Écrire un e-mail">
					<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="2" fill="none" stroke="currentColor" stroke-width="1.8" /><path d="M4 7l8 6 8-6" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" /></svg>
				</a>
			{/if}
			{#if champ.type === 'telephone' && texteACopier}
				<a class="icone mail" href="tel:{String(texteACopier).replace(/[^+\d]/g, '')}" aria-label="Appeler" title="Appeler">
					<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M6.6 3.5h2.6l1.3 4.2-2 1.4a12 12 0 0 0 6.4 6.4l1.4-2 4.2 1.3v2.6a2 2 0 0 1-2.2 2A16.5 16.5 0 0 1 4.6 5.7a2 2 0 0 1 2-2.2z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" /></svg>
				</a>
			{/if}
			{#if lienCliquable}
				<button type="button" class="icone mail" onclick={() => (edition = true)} aria-label="Modifier le lien" title="Modifier le lien">
					<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
				</button>
			{/if}
			{#if champ.type !== 'texte_long' && champ.type !== 'liste'}
				<button type="button" class="icone copier" onclick={copier} aria-label={copie ? 'Copié' : 'Copier'} title={copie ? 'Copié' : 'Copier'} disabled={!texteACopier}>
					{#if copie}
						<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M5 12l5 5 9-10" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" /></svg>
					{:else}
						<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2" fill="none" stroke="currentColor" stroke-width="1.8" /><path d="M5 15V6a2 2 0 0 1 2-2h9" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" /></svg>
					{/if}
				</button>
			{/if}
		</span>
	{/if}
</div>

<style>
	.champ {
		min-width: 0;
	}
	.champ label,
	.libelle {
		display: block;
		font-weight: 600;
		font-size: 0.9rem;
		margin: 0 0 0.35rem;
	}
	.zone {
		position: relative;
		display: block;
	}
	.zone input,
	.zone select {
		padding-right: 2.75rem;
	}
	.zone.deux input {
		padding-right: 5rem;
	}
	.lien-champ {
		display: block;
		padding: 0.65rem 5rem 0.65rem 0.8rem;
		line-height: normal;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		text-decoration: underline;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.icone {
		position: absolute;
		top: 50%;
		transform: translateY(-50%);
		right: 0.35rem;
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
	.icone:hover {
		background: var(--gris-bleute);
		color: var(--petrole);
	}
	.icone:disabled {
		opacity: 0.35;
		cursor: default;
	}
	.mail {
		right: 2.6rem;
	}
	.zone select ~ .copier {
		right: 1.6rem;
	}
	.herite::placeholder {
		color: var(--texte-doux);
		font-style: italic;
		opacity: 1;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
	}
	.pastilles button {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.8rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.pastilles button.on {
		background: var(--accent-clair);
		border-color: var(--citron);
		font-weight: 600;
	}
</style>
