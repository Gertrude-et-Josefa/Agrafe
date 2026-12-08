<script>
	import { tick } from 'svelte';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Liste déroulante avec une entrée « + Nouveau… » qui ouvre un petit champ de création.
	 * @type {{
	 *   id: string,
	 *   value: string,
	 *   options: { id: string, libelle: string }[],
	 *   vide?: string,
	 *   nouveau: string,
	 *   disabled?: boolean,
	 *   oncreer: (nom: string) => Promise<string>,
	 *   onchoix?: (id: string) => void
	 * }}
	 */
	let { id, value = $bindable(''), options, vide = 'Aucun', nouveau, disabled = false, oncreer, onchoix = undefined } = $props();

	const NOUVEAU = '__nouveau__';
	let creation = $state(false);
	let nom = $state('');
	let erreur = $state('');
	let occupe = $state(false);
	/** @type {HTMLInputElement | undefined} */
	let champ = $state();

	/** @param {Event & { currentTarget: HTMLSelectElement }} e */
	async function changer(e) {
		const v = e.currentTarget.value;
		if (v === NOUVEAU) {
			e.currentTarget.value = value;
			creation = true;
			await tick();
			champ?.focus();
			return;
		}
		value = v;
		onchoix?.(v);
	}

	async function creer() {
		if (!nom.trim()) return;
		occupe = true;
		erreur = '';
		try {
			const nv = await oncreer(nom.trim());
			value = nv;
			onchoix?.(nv);
			creation = false;
			nom = '';
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			occupe = false;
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

{#if creation}
	<div class="creation">
		<input {id} bind:this={champ} bind:value={nom} placeholder={nouveau} onkeydown={touche} />
		<button type="button" class="bouton" disabled={occupe || !nom.trim()} onclick={creer}>Créer</button>
		<button type="button" class="lien" onclick={() => (creation = false)}>Annuler</button>
	</div>
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
{:else}
	<select {id} {value} {disabled} onchange={changer}>
		<option value="">{vide}</option>
		{#each options as o (o.id)}<option value={o.id}>{o.libelle}</option>{/each}
		<option value={NOUVEAU}>+ {nouveau}…</option>
	</select>
{/if}

<style>
	.creation {
		display: flex;
		gap: 0.4rem;
		align-items: center;
	}
	.creation input {
		flex: 1;
		min-width: 0;
	}
	.creation .bouton {
		padding: 0.45rem 0.8rem;
	}
</style>
