<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';

	/** Référentiel des déclarations, en lecture seule (administratrices). */
	/** @type {any[]} */
	let lignes = $state([]);
	let erreur = $state('');
	let appellation = $state('');
	let texte = $state('');

	$effect(() => {
		supabase
			.from('referentiel_declarations')
			.select('*')
			.order('appellation')
			.order('intitule')
			.order('portee')
			.order('origine')
			.limit(2000)
			.then(({ data, error }) => {
				if (error) erreur = messageErreur(error);
				else lignes = data ?? [];
			});
	});

	const appellations = $derived([...new Set(lignes.map((l) => l.appellation))].sort((a, b) => a.localeCompare(b, 'fr')));
	const affichees = $derived.by(() => {
		const q = texte.trim().toLowerCase();
		const cmp = (/** @type {any} */ a, /** @type {any} */ b) => String(a ?? '').localeCompare(String(b ?? ''), 'fr');
		return lignes
			.toSorted((a, b) => cmp(a.appellation, b.appellation) || cmp(a.intitule, b.intitule) || cmp(a.portee, b.portee) || cmp(a.origine, b.origine))
			.filter(
			(l) =>
				(!appellation || l.appellation === appellation) &&
				(!q || [l.appellation, l.intitule, l.portee, l.destinataire, l.conditions, l.evenement].some((v) => String(v ?? '').toLowerCase().includes(q)))
		);
	});

	const groupes = $derived.by(() => {
		/** @type {Map<string, any[]>} */
		const m = new Map();
		for (const l of affichees) {
			if (!m.has(l.appellation)) m.set(l.appellation, []);
			/** @type {any[]} */ (m.get(l.appellation)).push(l);
		}
		return [...m].map(([appellation, lignes]) => ({ appellation, lignes }));
	});

	const MOIS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
	/** @param {any} l */
	function echeance(l) {
		const d = l.delai ? `${l.delai} ${l.unite ?? ''}`.trim() : '';
		switch (l.type_echeance) {
			case 'Date fixe': {
				const annee = l.annee_libelle ?? (l.decalage_annee ? `N+${l.decalage_annee}` : 'N');
				return `${l.echeance_jour === 1 ? '1er' : l.echeance_jour} ${MOIS[(l.echeance_mois ?? 1) - 1]} ${annee}`;
			}
			case "Avant l'événement":
				return d ? `${d} avant ${l.evenement}` : `Avant ${l.evenement}`;
			case "Après l'événement":
				return `${d} après ${l.evenement}`;
			case 'Encadré':
				return `${d} ${l.evenement}`;
			case 'Périodique':
				return l.periodicite ?? '';
			case 'Sans délai':
				return `Sans délai : ${l.evenement}`;
			default:
				return 'Non précisé';
		}
	}
</script>

<section class="carte vue">
	<div class="tete">
		<h2>Déclarations</h2>
		<span class="doux">{affichees.length} {affichees.length > 1 ? 'lignes' : 'ligne'}</span>
	</div>
	<div class="filtres">
		<label for="decl-app" class="visuellement-cache">Appellation</label>
		<select id="decl-app" bind:value={appellation}>
			<option value="">Toutes les appellations</option>
			{#each appellations as a (a)}<option value={a}>{a}</option>{/each}
		</select>
		<label for="decl-rech" class="visuellement-cache">Rechercher</label>
		<input id="decl-rech" type="search" placeholder="Rechercher" bind:value={texte} />
	</div>
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	{#each groupes as g (g.appellation)}
		<h3>{g.appellation}</h3>
		<ul class="liste">
			{#each g.lignes as l (l.id)}
				<li>
					<div class="ligne1">
						<strong>{l.intitule ?? l.declaration}</strong>
						{#if l.portee !== 'Toutes'}<span class="portee">{l.portee}</span>{/if}
						<span class="origine" class:formulaire={l.origine !== 'Cahier des charges'}>{l.origine ?? ''}</span>
					</div>
					<p class="echeance">{echeance(l)}{#if l.destinataire}{' · '}{l.destinataire}{/if}</p>
					{#if l.conditions}<p class="conditions">{l.conditions}</p>{/if}
					<small>{l.source ?? ''}</small>
				</li>
			{/each}
		</ul>
	{/each}
</section>

<style>
	.vue {
		flex: 999 1 420px;
		min-width: 0;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 0.75rem;
	}
	.tete {
		display: flex;
		justify-content: space-between;
		align-items: baseline;
		gap: 0.5rem;
	}
	h2 {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.4rem;
	}
	.doux {
		color: var(--texte-doux);
		font-size: 0.85rem;
		margin: 0;
	}
	.filtres {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
	.filtres > * {
		flex: 1 1 12rem;
	}
	h3 {
		margin: 0.5rem 0 0;
		font-size: 1rem;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.liste li {
		padding: 0.6rem 0;
		border-bottom: 1px solid var(--bord);
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
	}
	.ligne1 {
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 0.4rem;
	}
	.ligne1 strong {
		font-weight: 600;
	}
	.portee {
		color: var(--texte-doux);
		font-size: 0.88rem;
	}
	.echeance,
	.conditions {
		margin: 0;
		font-size: 0.9rem;
	}
	.conditions {
		color: var(--texte-doux);
	}
	.origine {
		margin-left: auto;
		font-size: 0.78rem;
		display: inline-block;
		padding: 0.05rem 0.45rem;
		border-radius: 999px;
		background: var(--accent-clair);
	}
	.origine.formulaire {
		background: var(--citron);
	}
	small {
		color: var(--texte-doux);
		font-size: 0.78rem;
	}
</style>
