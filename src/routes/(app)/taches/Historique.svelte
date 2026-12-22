<script>
	import { ref, nomEntreprise } from '#lib/referentiel.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { taches, estFaite, libelleTache } from '#lib/taches.svelte.js';

	/** @type {{ onouvrir: (t: any) => void, ouverte?: string | null }} */
	let { onouvrir, ouverte = null } = $props();

	let filtreTache = $state('');
	let filtreEntreprise = $state('');
	const optionsTaches = $derived(
		taches.catalogue
			.filter((c) => !c.archived_at)
			.map((c) => ({ id: c.id, libelle: c.nom }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'))
	);
	const optionsEntreprises = $derived(
		ref.entreprises
			.filter((e) => !e.deleted_at)
			.map((e) => ({ id: e.id, libelle: e.nom }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'))
	);
	const MOIS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
	const simple = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

	/** @param {any} t */
	const quand = (t) => new Date(t.fait_le ?? `${t.echeance}T00:00:00`);

	const mois = $derived.by(() => {
		const faites = taches.liste
			.filter(estFaite)
			.filter((t) => (!filtreTache || t.catalogue_id === filtreTache) && (!filtreEntreprise || t.entreprise_id === filtreEntreprise))
			.sort((a, b) => quand(b).getTime() - quand(a).getTime());
		/** @type {Map<string, { cle: string, titre: string, liste: any[] }>} */
		const groupes = new Map();
		for (const t of faites) {
			const d = quand(t);
			const cle = `${d.getFullYear()}-${d.getMonth()}`;
			if (!groupes.has(cle)) groupes.set(cle, { cle, titre: `${MOIS[d.getMonth()]} ${d.getFullYear()}`, liste: [] });
			groupes.get(cle)?.liste.push(t);
		}
		return [...groupes.values()];
	});
</script>

<div class="filtres">
	<div>
		<label for="hist-tache">Tâche</label>
		<ChoixCreation id="hist-tache" bind:value={filtreTache} vide="Toutes" options={optionsTaches} />
	</div>
	<div>
		<label for="hist-entreprise">Entreprise</label>
		<ChoixCreation id="hist-entreprise" bind:value={filtreEntreprise} vide="Toutes" options={optionsEntreprises} />
	</div>
</div>

{#each mois as m (m.cle)}
	<section class="mois">
		<h2><span>{m.titre}</span><span class="nombre">{m.liste.length}</span></h2>
		<ul>
			{#each m.liste as t (t.id)}
				<li>
					<button type="button" class="ligne" class:choisie={ouverte === t.id} onclick={() => onouvrir(t)}>
						<span class="date">
							<span class="jour-num">{quand(t).getDate()}</span>
							<span class="jour-nom">{quand(t).toLocaleDateString('fr-FR', { weekday: 'short' })}</span>
						</span>
						<span class="texte">
							<span class="nom">{libelleTache(t)}{#if t.complement}<small class="complement">{t.complement}</small>{/if}</span>
							<span class="ent">{nomEntreprise(t.entreprise_id) || 'Sans entreprise'}</span>
						</span>
						<span class="coche" aria-hidden="true">✓</span>
					</button>
				</li>
			{/each}
		</ul>
	</section>
{:else}
	<p class="doux">{filtreTache || filtreEntreprise ? 'Aucune tâche faite ne correspond.' : 'Aucune tâche faite.'}</p>
{/each}

<style>
	.filtres {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 220px), 1fr));
		gap: 0.5rem 1rem;
		margin-bottom: 1rem;
		max-width: 560px;
	}
	.filtres > div {
		min-width: 0;
	}
	.mois {
		margin-bottom: 1.25rem;
	}
	h2 {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		margin: 0 0 0.5rem;
		font-size: 1rem;
		text-transform: capitalize;
	}
	h2 .nombre {
		font-family: inherit;
		font-size: 0.75rem;
		font-weight: 600;
		padding: 0.1rem 0.5rem;
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
	}
	ul {
		list-style: none;
		margin: 0;
		padding: 0;
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(min(100%, 300px), 1fr));
		gap: 0.5rem;
	}
	.ligne {
		width: 100%;
		display: flex;
		align-items: center;
		gap: 0.8rem;
		padding: 0.6rem 0.8rem;
		font: inherit;
		text-align: left;
		color: var(--petrole);
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		cursor: pointer;
		transition: box-shadow 0.15s;
	}
	.ligne:hover {
		box-shadow: 0 4px 12px rgb(3 45 50 / 0.08);
	}
	.ligne.choisie {
		outline: 2px solid var(--petrole);
		outline-offset: 1px;
	}
	.date {
		flex: none;
		width: 2.8rem;
		height: 2.8rem;
		border-radius: var(--rayon-champ);
		background: var(--gris-bleute);
		display: flex;
		flex-direction: column;
		align-items: center;
		justify-content: center;
		line-height: 1.05;
	}
	.jour-num {
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.05rem;
	}
	.jour-nom {
		font-size: 0.68rem;
		color: var(--texte-doux);
	}
	.texte {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.nom {
		font-weight: 700;
		overflow-wrap: anywhere;
	}
	.ent {
		font-size: 0.85rem;
		color: var(--texte-doux);
		overflow-wrap: anywhere;
	}
	.coche {
		flex: none;
		width: 1.6rem;
		height: 1.6rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		font-size: 0.85rem;
		font-weight: 700;
		background: var(--accent-clair);
	}
	.doux {
		color: var(--texte-doux);
	}
	.complement {
		margin-left: 0.35em;
		font-weight: 500;
		font-size: 0.8em;
		color: var(--texte-doux);
	}
</style>
