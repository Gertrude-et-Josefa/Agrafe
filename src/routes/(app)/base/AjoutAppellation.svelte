<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { base, chargerLignes } from '#lib/base.svelte.js';

	/**
	 * Choisir dans le référentiel les appellations gérées : tous leurs codes
	 * sont copiés dans la base Appellations du prestataire.
	 * @type {{ ongletId: string, onfermer: () => void }}
	 */
	let { ongletId, onfermer } = $props();

	let texte = $state('');
	/** @type {{ siqo: string, appellation: string, codes: number, deja: boolean }[]} */
	let resultats = $state([]);
	let erreur = $state('');
	let recherche = $state(false);
	/** @type {string | null} */
	let enCours = $state(null);
	/** @type {string[]} */
	let ajoutees = $state([]);

	let minuteur = 0;
	$effect(() => {
		const q = texte;
		clearTimeout(minuteur);
		minuteur = window.setTimeout(() => chercher(q), 300);
		return () => clearTimeout(minuteur);
	});

	/** @param {string} q */
	async function chercher(q) {
		recherche = true;
		const { data, error } = await supabase.rpc('chercher_appellations', { p_espace: base.espaceId, p_texte: q.trim() });
		recherche = false;
		if (error) erreur = messageErreur(error);
		else {
			erreur = '';
			resultats = data ?? [];
		}
	}

	/** @param {{ siqo: string, appellation: string }} r */
	async function ajouter(r) {
		const cle = `${r.siqo}|${r.appellation}`;
		enCours = cle;
		erreur = '';
		try {
			const { error } = await supabase.rpc('ajouter_appellation', { p_espace: base.espaceId, p_siqo: r.siqo, p_appellation: r.appellation });
			if (error) throw error;
			ajoutees = [...ajoutees, cle];
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			enCours = null;
		}
	}

	async function fermer() {
		if (ajoutees.length) await chargerLignes(ongletId, true).catch(() => {});
		onfermer();
	}
</script>

<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && fermer()}>
	<section class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-app">
		<h2 id="titre-app">Ajouter une appellation</h2>
		<label for="rech-app" class="visuellement-cache">Rechercher une appellation</label>
		<!-- svelte-ignore a11y_autofocus -->
		<input id="rech-app" type="search" placeholder="Rechercher une appellation" bind:value={texte} autofocus />
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		<ul class="liste">
			{#each resultats as r (r.siqo + r.appellation)}
				{@const cle = `${r.siqo}|${r.appellation}`}
				<li>
					<span class="siqo">{r.siqo}</span>
					<span class="nom">{r.appellation}<small>{r.codes} {r.codes > 1 ? 'codes' : 'code'}</small></span>
					{#if r.deja || ajoutees.includes(cle)}
						<span class="fait">✓ Ajoutée</span>
					{:else}
						<button class="bouton petit" disabled={!!enCours} onclick={() => ajouter(r)}>{enCours === cle ? '…' : 'Ajouter'}</button>
					{/if}
				</li>
			{:else}
				<li class="vide">{recherche ? 'Recherche…' : 'Aucune appellation.'}</li>
			{/each}
		</ul>
		<div class="pied">
			<button class="bouton" onclick={fermer}>Terminer</button>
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
		display: flex;
		flex-direction: column;
		gap: 0.75rem;
		background: var(--carte);
		border-radius: var(--rayon);
		padding: 1.25rem;
		box-shadow: var(--ombre);
	}
	h2 {
		margin: 0;
		font-family: var(--police-titre);
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
		overflow: auto;
		min-height: 6rem;
	}
	.liste li {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		padding: 0.55rem 0.25rem;
		border-bottom: 1px solid var(--bord);
	}
	.siqo {
		flex: none;
		width: 3rem;
		font-size: 0.8rem;
		font-weight: 600;
		color: var(--texte-doux);
	}
	.nom {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	small,
	.vide {
		color: var(--texte-doux);
		font-size: 0.82rem;
	}
	.fait {
		flex: none;
		color: var(--succes);
		font-size: 0.9rem;
		font-weight: 600;
	}
	.pied {
		display: flex;
		justify-content: flex-end;
	}
</style>
