<script>
	import { fiches } from '#lib/fiches.svelte.js';

	/**
	 * Champ organisme : on tape, la liste se filtre ; un nom inconnu sera créé à l'enregistrement.
	 * @type {{ id: string, value?: string, onchoisir?: (nom: string) => void }}
	 */
	let { id, value = $bindable(''), onchoisir = undefined } = $props();

	let ouvert = $state(false);
	let actif = $state(-1);
	let depart = '';
	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();

	const choix = $derived.by(() => {
		const q = sansAccent(value.trim());
		const liste = fiches.organismes
			.filter((o) => !o.archived_at)
			.map((o) => o.nom)
			.filter((n) => !q || sansAccent(n).includes(q))
			.sort((a, b) => a.localeCompare(b, 'fr'));
		const exact = liste.some((n) => sansAccent(n) === q);
		return { liste, nouveau: q && !exact ? value.trim() : '' };
	});
	const total = $derived(choix.liste.length + (choix.nouveau ? 1 : 0));

	/** @param {string} nom */
	function choisir(nom) {
		value = nom;
		ouvert = false;
		actif = -1;
		if (nom !== depart) onchoisir?.(nom);
		depart = nom;
	}

	/** @param {KeyboardEvent} e */
	function touche(e) {
		if (e.key === 'ArrowDown') {
			e.preventDefault();
			ouvert = true;
			actif = Math.min(actif + 1, total - 1);
		} else if (e.key === 'ArrowUp') {
			e.preventDefault();
			actif = Math.max(actif - 1, 0);
		} else if (e.key === 'Enter' && ouvert && actif >= 0) {
			e.preventDefault();
			choisir(actif < choix.liste.length ? choix.liste[actif] : choix.nouveau);
		} else if (e.key === 'Escape') {
			ouvert = false;
		}
	}
</script>

<div class="choix">
	<input
		{id}
		bind:value
		autocomplete="off"
		role="combobox"
		aria-expanded={ouvert && total > 0}
		aria-controls="{id}-liste"
		onfocus={() => ((ouvert = true), (depart = value))}
		oninput={() => ((ouvert = true), (actif = -1))}
		onkeydown={touche}
		onblur={() => setTimeout(() => {
			if (ouvert) {
				ouvert = false;
				if (value !== depart) onchoisir?.(value);
				depart = value;
			}
		}, 150)}
	/>
	{#if ouvert && total > 0}
		<ul class="liste" id="{id}-liste" role="listbox">
			{#each choix.liste as nom, i (nom)}
				<li role="option" aria-selected={i === actif}>
					<button type="button" tabindex="-1" class:actif={i === actif} onmousedown={(e) => e.preventDefault()} onclick={() => choisir(nom)}>{nom}</button>
				</li>
			{/each}
			{#if choix.nouveau}
				<li role="option" aria-selected={actif === choix.liste.length}>
					<button type="button" tabindex="-1" class="nouveau" class:actif={actif === choix.liste.length} onmousedown={(e) => e.preventDefault()} onclick={() => choisir(choix.nouveau)}>+ {choix.nouveau}</button>
				</li>
			{/if}
		</ul>
	{/if}
</div>

<style>
	.choix {
		position: relative;
	}
	.choix input {
		width: 100%;
	}
	.liste {
		position: absolute;
		z-index: 20;
		top: calc(100% + 4px);
		left: 0;
		right: 0;
		max-height: 15rem;
		overflow-y: auto;
		margin: 0;
		padding: 0.3rem;
		list-style: none;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: 0 12px 28px rgb(3 45 50 / 0.14);
	}
	.liste button {
		display: block;
		width: 100%;
		padding: 0.5rem 0.65rem;
		border: 0;
		border-radius: calc(var(--rayon) * 0.6);
		background: none;
		color: inherit;
		font: inherit;
		text-align: left;
		cursor: pointer;
	}
	.liste button:hover,
	.liste button.actif {
		background: var(--accent-clair);
	}
	.nouveau {
		color: var(--texte-doux);
	}
</style>
