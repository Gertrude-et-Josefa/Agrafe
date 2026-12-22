<script>
	import { taches } from '#lib/taches.svelte.js';
	import { acces, accesDuClient, chargerAcces, ouvrirAcces } from '#lib/acces.svelte.js';

	/**
	 * Boutons vers les sites renseignés dans l'onglet Liens pour cette entreprise :
	 * un clic copie l'identifiant et ouvre le site. Un site secondaire reprend
	 * l'identifiant du site principal s'il n'a pas le sien.
	 * @type {{ client: any, entreprise: any }}
	 */
	let { client, entreprise } = $props();

	$effect(() => {
		taches.espaceId;
		chargerAcces();
	});

	/** @type {string | null} */
	let copie = $state(null);

	const boutons = $derived.by(() => {
		const lignes = accesDuClient(client.id).filter((a) => a.site_id && a.identifiant);
		/** identifiant pour ce site : celui de l'entreprise, sinon celui valable pour toutes @param {string} siteId */
		const ident = (siteId) => {
			const l = lignes.filter((a) => a.site_id === siteId);
			return (l.find((a) => a.entreprise_id === entreprise.id) ?? l.find((a) => !a.entreprise_id))?.identifiant ?? null;
		};
		/** @type {{ id: string, nom: string, url: string, identifiant: string, secondaire: boolean }[]} */
		const liste = [];
		const principaux = acces.sites.filter((x) => !x.parent_id || !acces.sites.some((p) => p.id === x.parent_id));
		for (const p of principaux) {
			const idP = ident(p.id);
			if (idP) liste.push({ id: p.id, nom: p.type, url: p.url, identifiant: idP, secondaire: false });
			for (const enfant of acces.sites.filter((x) => x.parent_id === p.id)) {
				const idE = ident(enfant.id) ?? idP;
				if (idE) liste.push({ id: enfant.id, nom: enfant.type, url: enfant.url, identifiant: idE, secondaire: true });
			}
		}
		return liste;
	});

	let ouvert = $state(false);
	/** @type {HTMLElement | undefined} */
	let zone = $state();
	// Fermeture au clic ailleurs ou avec Échap
	$effect(() => {
		if (!ouvert) return;
		const clic = (/** @type {MouseEvent} */ e) => zone && !zone.contains(/** @type {Node} */ (e.target)) && (ouvert = false);
		const touche = (/** @type {KeyboardEvent} */ e) => e.key === 'Escape' && (ouvert = false);
		document.addEventListener('click', clic, true);
		document.addEventListener('keydown', touche);
		return () => {
			document.removeEventListener('click', clic, true);
			document.removeEventListener('keydown', touche);
		};
	});

	/** @param {{ id: string, url: string, identifiant: string }} b */
	function ouvrir(b) {
		if (ouvrirAcces({ site_id: b.id, url: b.url, identifiant: b.identifiant })) {
			copie = b.id;
			setTimeout(() => {
				if (copie === b.id) copie = null;
				ouvert = false;
			}, 900);
		}
	}
</script>

{#snippet fleche()}
	<svg viewBox="0 0 24 24" width="14" height="14" aria-hidden="true"><path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" /></svg>
{/snippet}

{#if boutons.length}
	<div class="sites" bind:this={zone}>
		<button type="button" class="declencheur" aria-expanded={ouvert} aria-haspopup="menu" onclick={() => (ouvert = !ouvert)}>
			{@render fleche()} Sites ({boutons.length})
			<svg class="chevron" class:retourne={ouvert} viewBox="0 0 24 24" width="14" height="14" aria-hidden="true"><path d="M6 9l6 6 6-6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" /></svg>
		</button>
		{#if ouvert}
			<ul class="menu" role="menu" aria-label="Sites">
				{#each boutons as b (b.id)}
					<li role="none">
						<button type="button" role="menuitem" class:secondaire={b.secondaire} title="Ouvrir {b.nom} (identifiant copié)" onclick={() => ouvrir(b)}>
							<span class="nom">{b.nom}</span>
							{#if copie === b.id}
								<small>Identifiant copié</small>
							{:else}
								{@render fleche()}
							{/if}
						</button>
					</li>
				{/each}
			</ul>
		{/if}
	</div>
{/if}

<style>
	.sites {
		position: relative;
	}
	.declencheur {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		padding: 0.45rem 0.9rem;
		border: 1px solid var(--citron);
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
		font: inherit;
		font-size: 0.9rem;
		font-weight: 600;
		cursor: pointer;
	}
	.declencheur:hover,
	.declencheur[aria-expanded='true'] {
		background: var(--citron);
	}
	.chevron {
		transition: transform 0.15s;
	}
	.chevron.retourne {
		transform: rotate(180deg);
	}
	.menu {
		position: absolute;
		right: 0;
		top: calc(100% + 0.35rem);
		z-index: 30;
		min-width: 15rem;
		max-width: min(22rem, 90vw);
		max-height: 60vh;
		overflow-y: auto;
		list-style: none;
		margin: 0;
		padding: 0.3rem;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: 0 8px 24px rgb(0 0 0 / 12%);
	}
	.menu button {
		width: 100%;
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 0.75rem;
		padding: 0.5rem 0.7rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: none;
		color: var(--texte);
		font: inherit;
		font-size: 0.92rem;
		text-align: left;
		cursor: pointer;
	}
	.menu button.secondaire {
		padding-left: 1.6rem;
		color: var(--texte-doux);
	}
	.menu button:hover,
	.menu button:focus-visible {
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.menu small {
		color: var(--corail);
		white-space: nowrap;
	}
	.nom {
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	@media (max-width: 700px) {
		.menu {
			right: auto;
			left: 0;
		}
	}
</style>
