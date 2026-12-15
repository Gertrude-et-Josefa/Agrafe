<script>
	import { tick } from 'svelte';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Liste déroulante avec zone de recherche et création sur place (« + Nouveau… »).
	 * Une option peut porter un texte de recherche en plus de son libellé (ex. les entreprises d'un client).
	 * @type {{
	 *   id: string,
	 *   value: string,
	 *   options: { id: string, libelle: string, detail?: string }[],
	 *   vide?: string,
	 *   nouveau?: string,
	 *   disabled?: boolean,
	 *   oncreer?: (nom: string) => Promise<string>,
	 *   onchoix?: (id: string) => void
	 * }}
	 */
	let { id, value = $bindable(''), options, vide = 'Aucun', nouveau = '', disabled = false, oncreer = undefined, onchoix = undefined } = $props();

	let ouvert = $state(false);
	let recherche = $state('');
	let choix = $state(0);
	let erreur = $state('');
	let occupe = $state(false);
	// « + Nouveau… » cliqué sans nom : le champ de recherche sert à saisir le nom
	let saisieNom = $state(false);
	/** @type {HTMLInputElement | undefined} */
	let champ = $state();

	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

	let libelle = $derived(options.find((o) => o.id === value)?.libelle ?? vide);

	/** Lignes affichées : « aucun », les options filtrées, puis la création */
	let lignes = $derived.by(() => {
		const q = sansAccent(recherche.trim());
		const trouvees = options.filter((o) => !q || sansAccent(`${o.libelle} ${o.detail ?? ''}`).includes(q));
		/** @type {{ type: 'vide' | 'option' | 'creer', id?: string, libelle: string, detail?: string }[]} */
		const l = [];
		if (!q) l.push({ type: 'vide', libelle: vide });
		for (const o of trouvees) l.push({ type: 'option', id: o.id, libelle: o.libelle, detail: o.detail });
		if (oncreer) l.push({ type: 'creer', libelle: q ? `+ Créer « ${recherche.trim()} »` : `+ ${nouveau}…` });
		return l;
	});

	async function ouvrir() {
		if (disabled) return;
		ouvert = true;
		saisieNom = false;
		recherche = '';
		erreur = '';
		choix = Math.max(0, lignes.findIndex((l) => l.id === value));
		await tick();
		champ?.focus();
	}

	/** @param {(typeof lignes)[number]} l */
	async function valider(l) {
		if (l.type === 'creer') {
			const nom = recherche.trim();
			if (!nom || !oncreer) {
				saisieNom = true;
				champ?.focus();
				erreur = '';
				return;
			}
			occupe = true;
			try {
				const nv = await oncreer(nom);
				value = nv;
				onchoix?.(nv);
				ouvert = false;
				saisieNom = false;
			} catch (e) {
				erreur = messageErreur(e);
			} finally {
				occupe = false;
			}
			return;
		}
		value = l.type === 'vide' ? '' : (l.id ?? '');
		onchoix?.(value);
		ouvert = false;
	}

	/** @param {KeyboardEvent} e */
	function touche(e) {
		if (e.key === 'ArrowDown') {
			e.preventDefault();
			choix = (choix + 1) % lignes.length;
		} else if (e.key === 'ArrowUp') {
			e.preventDefault();
			choix = (choix - 1 + lignes.length) % lignes.length;
		} else if (e.key === 'Enter') {
			e.preventDefault();
			valider(lignes[choix]);
		} else if (e.key === 'Escape') {
			e.preventDefault();
			ouvert = false;
		}
	}
</script>

<div class="choix">
	<button type="button" {id} class="declencheur" {disabled} aria-haspopup="listbox" aria-expanded={ouvert} onclick={ouvrir}>
		<span class:vide={!value}>{libelle}</span>
		<span class="fleche" aria-hidden="true">▾</span>
	</button>

	{#if ouvert}
		<div class="voile" role="presentation" onclick={() => (ouvert = false)}></div>
		<div class="panneau">
			<input
				bind:this={champ}
				bind:value={recherche}
				placeholder={saisieNom ? `Nom : ${nouveau.toLowerCase()}` : 'Rechercher'}
				autocomplete="off"
				oninput={() => (choix = 0)}
				onkeydown={touche}
				aria-label="Rechercher"
			/>
			<ul role="listbox">
				{#each lignes as l, i (l.type + (l.id ?? '') + l.libelle)}
					<li
						role="option"
						aria-selected={i === choix}
						class:creer={l.type === 'creer'}
						class:courant={l.type !== 'creer' && (l.id ?? '') === value}
						onmousedown={(e) => (e.preventDefault(), valider(l))}
					>
						{l.libelle}
						{#if l.detail}<span class="detail">{l.detail}</span>{/if}
					</li>
				{/each}
			</ul>
			{#if occupe}<p class="info">Création…</p>{/if}
			{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		</div>
	{/if}
</div>

<style>
	.choix {
		position: relative;
		min-width: 0;
	}
	.declencheur {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 0.5rem;
		width: 100%;
		font: inherit;
		text-align: left;
		padding: 0.65rem 0.8rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--texte);
		cursor: pointer;
	}
	.declencheur:disabled {
		cursor: default;
		color: var(--texte-doux);
		background: var(--fond);
	}
	.declencheur span:first-child {
		min-width: 0;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.vide,
	.fleche {
		color: var(--texte-doux);
	}
	.voile {
		position: fixed;
		inset: 0;
		z-index: 24;
	}
	.panneau {
		position: absolute;
		left: 0;
		right: 0;
		top: calc(100% + 0.25rem);
		z-index: 25;
		min-width: 14rem;
		padding: 0.4rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
		box-shadow: 0 6px 20px rgb(3 45 50 / 0.15);
	}
	.panneau input {
		margin-bottom: 0.3rem;
	}
	ul {
		list-style: none;
		margin: 0;
		padding: 0;
		max-height: 260px;
		overflow: auto;
	}
	li {
		padding: 0.5rem 0.6rem;
		border-radius: calc(var(--rayon-champ) - 2px);
		cursor: pointer;
	}
	li[aria-selected='true'] {
		background: var(--accent-clair);
	}
	li.courant {
		font-weight: 600;
	}
	li.creer {
		color: var(--petrole);
		font-weight: 600;
		border-top: 1px solid var(--bord);
		border-radius: 0;
		margin-top: 0.2rem;
	}
	.detail {
		display: block;
		font-size: 0.8rem;
		color: var(--texte-doux);
	}
	.info {
		margin: 0.3rem 0.6rem;
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
</style>
