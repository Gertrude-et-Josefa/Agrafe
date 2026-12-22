<script>
	/**
	 * Liste d'e-mails d'un contact, chacun avec un libellé libre (Pro, Perso…).
	 * onchange est appelé quand une ligne est quittée, ajoutée ou retirée (enregistrement immédiat possible).
	 * @type {{ id: string, liste: { id?: string, email: string, libelle?: string | null }[], onchange?: () => void }}
	 */
	let { id, liste = $bindable(), onchange } = $props();

	/** @type {HTMLElement | undefined} */
	let zone = $state();

	async function ajouter() {
		liste = [...liste, { email: '', libelle: '' }];
		await Promise.resolve();
		/** @type {HTMLInputElement | null | undefined} */ (zone?.querySelector('.ligne:last-child input[type=email]'))?.focus();
	}
	/** @param {number} i */
	function retirer(i) {
		const vide = !liste[i].email?.trim();
		liste = liste.filter((_, j) => j !== i);
		if (!vide) onchange?.();
	}
	/** Une ligne quittée : enregistrement si l'adresse est remplie @param {FocusEvent} e @param {number} i */
	function quitter(e, i) {
		const ligne = /** @type {HTMLElement} */ (e.currentTarget);
		if (ligne.contains(/** @type {Node | null} */ (e.relatedTarget))) return;
		if (liste[i]?.email?.trim()) onchange?.();
	}
</script>

<div class="emails" bind:this={zone}>
	{#each liste as e, i (i)}
		<div class="ligne" onfocusout={(ev) => quitter(ev, i)}>
			<label class="visuellement-cache" for="{id}-mail-{i}">E-mail {i + 1}</label>
			<input id="{id}-mail-{i}" type="email" bind:value={e.email} />
			<label class="visuellement-cache" for="{id}-lib-{i}">Libellé de l'e-mail {i + 1}</label>
			<input id="{id}-lib-{i}" class="libelle" list="{id}-libelles" placeholder="Libellé" bind:value={e.libelle} />
			{#if e.email && /^\S+@\S+\.\S+$/.test(e.email.trim())}
				<a class="icone" href="mailto:{e.email.trim()}" aria-label="Écrire à {e.email}" title="Écrire">
					<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M4 6h16v12H4zM4 7l8 6 8-6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round" /></svg>
				</a>
			{/if}
			<button type="button" class="icone" aria-label="Retirer cet e-mail" title="Retirer" onclick={() => retirer(i)}>×</button>
		</div>
	{/each}
	<datalist id="{id}-libelles"><option value="Pro"></option><option value="Perso"></option></datalist>
	<button type="button" class="lien ajout" onclick={ajouter}>+ E-mail</button>
</div>

<style>
	.emails {
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
		align-items: flex-start;
	}
	.ligne {
		display: flex;
		gap: 0.4rem;
		align-items: center;
		width: 100%;
	}
	.ligne input[type='email'] {
		flex: 1 1 auto;
		min-width: 0;
	}
	.ligne .libelle {
		flex: 0 0 7.5rem;
		min-width: 0;
	}
	.icone {
		flex: none;
		display: inline-flex;
		align-items: center;
		justify-content: center;
		width: 2rem;
		height: 2rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: none;
		color: var(--texte-doux);
		font: inherit;
		font-size: 1.1rem;
		cursor: pointer;
	}
	.icone:hover {
		color: var(--petrole);
		background: var(--accent-clair);
	}
	.ajout {
		font-size: 0.9rem;
	}
</style>
