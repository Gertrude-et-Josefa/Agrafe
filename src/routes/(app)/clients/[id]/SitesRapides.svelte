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

	/** @param {{ id: string, url: string, identifiant: string }} b */
	function ouvrir(b) {
		if (ouvrirAcces({ site_id: b.id, url: b.url, identifiant: b.identifiant })) {
			copie = b.id;
			setTimeout(() => copie === b.id && (copie = null), 2500);
		}
	}
</script>

{#if boutons.length}
	<nav class="sites-rapides" aria-label="Sites">
		{#each boutons as b (b.id)}
			<button type="button" class="site" class:secondaire={b.secondaire} title="Ouvrir {b.nom} (identifiant copié)" onclick={() => ouvrir(b)}>
				{#if copie === b.id}
					<svg viewBox="0 0 24 24" width="14" height="14" aria-hidden="true"><path d="M5 12l5 5 9-10" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" /></svg>
				{:else}
					<svg viewBox="0 0 24 24" width="14" height="14" aria-hidden="true"><path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" /></svg>
				{/if}
				{b.nom}
			</button>
		{/each}
	</nav>
{/if}

<style>
	.sites-rapides {
		display: flex;
		flex-wrap: wrap;
		gap: 0.45rem;
		margin: -0.25rem 0 1rem;
	}
	.site {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		padding: 0.4rem 0.8rem;
		border: 1px solid var(--citron);
		border-radius: var(--rayon-champ);
		background: var(--accent-clair);
		color: var(--petrole);
		font: inherit;
		font-size: 0.85rem;
		font-weight: 600;
		cursor: pointer;
		transition: background 0.15s, transform 0.15s;
	}
	.site.secondaire {
		background: var(--carte);
		border-color: var(--bord);
		font-weight: 500;
	}
	.site:hover,
	.site:focus-visible {
		background: var(--citron);
		border-color: var(--citron);
		transform: translateY(-1px);
	}
</style>
