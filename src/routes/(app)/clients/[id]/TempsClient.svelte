<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { ref, nomEntreprise } from '#lib/referentiel.svelte.js';
	import { secondes, hm, versChampJour } from '#lib/duree.js';
	import { libelleStatut } from '#lib/statut.js';

	/** @type {{ client: any, entreprises: any[] }} */
	let { client, entreprises } = $props();

	const auj = new Date();
	let mois = $state(new Date(auj.getFullYear(), auj.getMonth(), 1));
	let entrepriseId = $state('');
	/** @type {any[]} */
	let temps = $state([]);
	let erreur = $state('');
	let charge = $state(false);

	const du = $derived(versChampJour(mois));
	const au = $derived(versChampJour(new Date(mois.getFullYear(), mois.getMonth() + 1, 0)));
	const libelleMois = $derived(mois.toLocaleDateString('fr-FR', { month: 'long', year: 'numeric' }));

	$effect(() => {
		const debut = new Date(mois);
		const fin = new Date(mois.getFullYear(), mois.getMonth() + 1, 1);
		charge = false;
		supabase
			.from('temps')
			.select('id, debut, fin, note, entreprise_id, facturable, facture, paye, temps_etiquettes(etiquette_id)')
			.eq('client_id', client.id)
			.is('deleted_at', null)
			.not('fin', 'is', null)
			.gte('debut', debut.toISOString())
			.lt('debut', fin.toISOString())
			.order('debut', { ascending: false })
			.then(({ data, error }) => {
				if (error) erreur = messageErreur(error);
				temps = data ?? [];
				charge = true;
			});
	});

	/** @param {number} sens */
	const decaler = (sens) => (mois = new Date(mois.getFullYear(), mois.getMonth() + sens, 1));

	const liste = $derived(entrepriseId ? temps.filter((t) => (t.entreprise_id ?? client.entreprise_defaut_id) === entrepriseId) : temps);
	/** @param {any[]} l */
	const minutes = (l) => l.reduce((s, t) => s + secondes(t.debut, t.fin), 0) / 60;
	const realise = $derived(minutes(liste));
	const facturable = $derived(minutes(liste.filter((t) => t.facturable)));
	const facture = $derived(minutes(liste.filter((t) => t.facture)));
	const resteAFacturer = $derived(minutes(liste.filter((t) => t.facturable && !t.facture)));

	/** @param {any} t */
	const etiquettes = (t) =>
		(t.temps_etiquettes ?? [])
			.map((/** @type {any} */ x) => ref.etiquettes.find((e) => e.id === x.etiquette_id)?.nom)
			.filter(Boolean)
			.join(', ');
</script>

<div class="barre">
	<div class="periode">
		<button class="fleche" aria-label="Mois précédent" onclick={() => decaler(-1)}>←</button>
		<span class="mois">{libelleMois}</span>
		<button class="fleche" aria-label="Mois suivant" onclick={() => decaler(1)}>→</button>
		{#if entreprises.length > 1}
			<label for="tc-ent" class="visuellement-cache">Entreprise</label>
			<select id="tc-ent" bind:value={entrepriseId}>
				<option value="">Toutes les entreprises</option>
				{#each entreprises as e (e.id)}<option value={e.id}>{e.nom}</option>{/each}
			</select>
		{/if}
	</div>
	<a class="bouton secondaire" href="/temps/rapport?client={client.id}&du={du}&au={au}">Rapport et PDF</a>
</div>

<div class="totaux">
	<div class="total"><strong>{hm(realise)}</strong><span>Réalisé</span></div>
	<div class="total"><strong>{hm(facturable)} <small>{(facturable / 60).toLocaleString('fr-FR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} h</small></strong><span>Facturable</span></div>
	<div class="total"><strong>{hm(facture)}</strong><span>Déjà facturé</span></div>
	<div class="total fort"><strong>{hm(resteAFacturer)} <small>{(resteAFacturer / 60).toLocaleString('fr-FR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} h</small></strong><span>Reste à facturer</span></div>
</div>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if charge && !liste.length}
	<p class="vide">Aucun temps ce mois-ci.</p>
{:else if liste.length}
	<div class="defile">
		<table>
			<thead><tr><th scope="col">Date</th><th scope="col">Entreprise</th><th scope="col">Description</th><th scope="col">Durée</th><th scope="col">Statut</th></tr></thead>
			<tbody>
				{#each liste as t (t.id)}
					<tr>
						<td class="nowrap">{new Date(t.debut).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' })}</td>
						<td>{nomEntreprise(t.entreprise_id ?? client.entreprise_defaut_id)}</td>
						<td>{t.note ?? ''}{#if etiquettes(t)} <em class="etiq">{etiquettes(t)}</em>{/if}</td>
						<td class="nowrap">{hm(secondes(t.debut, t.fin) / 60)}</td>
						<td><span class="statut" class:a-facturer={t.facturable && !t.facture}>{libelleStatut(t)}</span></td>
					</tr>
				{/each}
			</tbody>
		</table>
	</div>
{/if}

<style>
	.barre {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		gap: 0.75rem;
		align-items: center;
	}
	.periode {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
	}
	.fleche {
		font: inherit;
		width: 2.4rem;
		height: 2.4rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.mois {
		font-weight: 600;
		min-width: 9rem;
		text-align: center;
		text-transform: capitalize;
	}
	.periode select {
		width: auto;
	}
	.totaux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 170px), 1fr));
		gap: 0.75rem;
		margin: 1rem 0;
	}
	.total {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.8rem 1rem;
		display: flex;
		flex-direction: column;
	}
	.total strong {
		font-family: var(--police-titre);
		font-size: 1.6rem;
		color: var(--petrole);
	}
	.total small {
		font-size: 1rem;
		font-weight: 600;
		margin-left: 0.4rem;
	}
	.total span {
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.total.fort {
		background: var(--citron);
		border-color: var(--citron);
	}
	.total.fort span {
		color: var(--petrole);
	}
	.defile {
		position: relative;
		overflow-x: auto;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
	}
	table {
		width: 100%;
		border-collapse: collapse;
	}
	th,
	td {
		text-align: left;
		padding: 0.6rem 0.75rem;
		border-bottom: 1px solid var(--bord);
	}
	thead th {
		font-size: 0.8rem;
		color: var(--texte-doux);
	}
	.nowrap {
		white-space: nowrap;
	}
	.etiq {
		color: var(--texte-doux);
		margin-left: 0.3rem;
	}
	.statut {
		font-size: 0.85rem;
		padding: 0.1rem 0.55rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		white-space: nowrap;
	}
	.statut.a-facturer {
		background: var(--citron);
	}
	.vide {
		color: var(--texte-doux);
	}
</style>
