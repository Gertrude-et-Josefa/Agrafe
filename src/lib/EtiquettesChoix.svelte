<script>
	import { tick } from 'svelte';
	import { ref, creerEtiquette, archiver } from '#lib/referentiel.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Étiquettes à cocher, avec création d'une nouvelle étiquette sur place.
	 * @type {{ selection: string[], onbascule: (id: string) => void | Promise<void>, exclure?: (string | undefined)[] }}
	 */
	let { selection, onbascule, exclure = [] } = $props();

	let creation = $state(false);
	let nom = $state('');
	let erreur = $state('');
	/** @type {HTMLInputElement | undefined} */
	let champ = $state();

	async function ouvrir() {
		creation = true;
		await tick();
		champ?.focus();
	}

	async function creer() {
		const n = nom.trim();
		if (!n) return;
		erreur = '';
		try {
			const existante = ref.etiquettes.find((e) => e.nom.toLowerCase() === n.toLowerCase());
			if (existante?.archived_at) await archiver('etiquettes', existante.id, false);
			const e = existante ?? (await creerEtiquette(n));
			if (!selection.includes(e.id)) await onbascule(e.id);
			nom = '';
			creation = false;
		} catch (err) {
			erreur = messageErreur(err);
		}
	}

	/** @param {KeyboardEvent} e */
	function touche(e) {
		if (e.key === 'Enter') {
			e.preventDefault();
			creer();
		} else if (e.key === 'Escape') {
			e.preventDefault();
			creation = false;
		}
	}
</script>

<div class="etiquettes" role="group" aria-label="Étiquettes">
	{#each ref.etiquettes.filter((e) => !exclure.includes(e.id) && (!e.archived_at || selection.includes(e.id))) as et (et.id)}
		<button type="button" class="etiquette" aria-pressed={selection.includes(et.id)} onclick={() => onbascule(et.id)}>
			{selection.includes(et.id) ? '✓ ' : ''}{et.nom}
		</button>
	{/each}
	{#if creation}
		<span class="creation">
			<input bind:this={champ} bind:value={nom} placeholder="Nouvelle étiquette" onkeydown={touche} onblur={() => !nom.trim() && (creation = false)} />
			<button type="button" class="etiquette" onclick={creer} disabled={!nom.trim()}>Créer</button>
		</span>
	{:else}
		<button type="button" class="etiquette ajout" onclick={ouvrir}>+ Étiquette</button>
	{/if}
</div>
{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

<style>
	.etiquettes {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem;
		margin-top: 0.75rem;
	}
	.etiquette {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.75rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--texte);
		cursor: pointer;
	}
	.etiquette[aria-pressed='true'] {
		background: var(--accent-clair);
		border-color: var(--petrole);
		font-weight: 600;
	}
	.ajout {
		border-style: dashed;
		color: var(--texte-doux);
	}
	.creation {
		display: inline-flex;
		gap: 0.3rem;
		align-items: center;
	}
	.creation input {
		width: 11rem;
		padding: 0.35rem 0.7rem;
		border-radius: 999px;
		font-size: 0.9rem;
	}
</style>
