<script>
	import { supabase } from '#lib/supabase.js';
	import { espaces } from '#lib/espace.svelte.js';
	import { ref, clientsActifs } from '#lib/referentiel.svelte.js';
	import { taches } from '#lib/taches.svelte.js';
	import { secondes, minutesArrondies, hm, versChampJour } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Statistiques par tâche : temps facturable (arrondi comme les rapports) et montant,
	 * en moyenne par tâche réalisée. Montant : taux du client, sinon taux de l'espace.
	 */

	const aujourdhui = new Date();
	let du = $state(versChampJour(new Date(aujourdhui.getFullYear() - 1, aujourdhui.getMonth(), aujourdhui.getDate() + 1)));
	let au = $state(versChampJour(aujourdhui));
	let clientId = $state('');
	/** @type {any[]} */
	let temps = $state([]);
	/** @type {Map<string, any>} */
	let tachesVues = $state(new Map());
	let chargement = $state(false);
	let erreur = $state('');

	const pas = $derived(ref.reglages.arrondi_minutes ?? 15);
	const euros = (/** @type {number} */ n) => n.toLocaleString('fr-FR', { style: 'currency', currency: 'EUR', maximumFractionDigits: 0 });

	$effect(() => {
		const espace = espaces.actifId;
		const [d, a] = [du, au];
		if (!espace || !d || !a) return;
		charger(espace, d, a);
	});

	/** @param {string} espace @param {string} d @param {string} a */
	async function charger(espace, d, a) {
		chargement = true;
		try {
			const fin = new Date(`${a}T00:00:00`);
			fin.setDate(fin.getDate() + 1);
			const { data, error } = await supabase
				.from('temps')
				.select('id, debut, fin, tache_id, client_id, facturable')
				.eq('espace_id', espace)
				.is('deleted_at', null)
				.not('fin', 'is', null)
				.not('tache_id', 'is', null)
				.eq('facturable', true)
				.gte('debut', new Date(`${d}T00:00:00`).toISOString())
				.lt('debut', fin.toISOString());
			if (error) throw error;
			const ids = [...new Set((data ?? []).map((t) => t.tache_id))];
			/** @type {Map<string, any>} */
			const m = new Map();
			for (let i = 0; i < ids.length; i += 200) {
				const r = await supabase.from('taches').select('id, catalogue_id, nom, client_id').in('id', ids.slice(i, i + 200));
				if (r.error) throw r.error;
				for (const t of r.data ?? []) m.set(t.id, t);
			}
			temps = data ?? [];
			tachesVues = m;
			erreur = '';
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			chargement = false;
		}
	}

	const tauxClient = (/** @type {string | null} */ id) => Number(ref.clients.find((c) => c.id === id)?.taux_horaire ?? ref.reglages.taux_horaire ?? 0);
	const nomModele = (/** @type {any} */ t) => (t?.catalogue_id ? (taches.catalogue.find((c) => c.id === t.catalogue_id)?.nom ?? t.nom) : t?.nom) ?? 'Tâche';

	/** Une ligne par modèle de tâche : chaque tâche réalisée compte une fois, son temps arrondi par tâche */
	const lignes = $derived.by(() => {
		/** @type {Map<string, { sec: number, client: string | null, cle: string, nom: string }>} */
		const parTache = new Map();
		for (const t of temps) {
			const ta = tachesVues.get(t.tache_id);
			const client = t.client_id ?? ta?.client_id ?? null;
			if (clientId && client !== clientId) continue;
			const cle = ta?.catalogue_id ?? `nom:${ta?.nom ?? ''}`;
			const x = parTache.get(t.tache_id) ?? { sec: 0, client, cle, nom: nomModele(ta) };
			x.sec += secondes(t.debut, t.fin);
			parTache.set(t.tache_id, x);
		}
		/** @type {Map<string, { nom: string, nombre: number, minutes: number, montant: number, min: number, max: number, clients: Set<string> }>} */
		const m = new Map();
		for (const x of parTache.values()) {
			const minutes = minutesArrondies(x.sec, pas);
			const montant = (minutes / 60) * tauxClient(x.client);
			const l = m.get(x.cle) ?? { nom: x.nom, nombre: 0, minutes: 0, montant: 0, min: Infinity, max: 0, clients: new Set() };
			l.nombre++;
			l.minutes += minutes;
			l.montant += montant;
			l.min = Math.min(l.min, minutes);
			l.max = Math.max(l.max, minutes);
			if (x.client) l.clients.add(x.client);
			m.set(x.cle, l);
		}
		return [...m.values()].sort((a, b) => b.nombre - a.nombre || a.nom.localeCompare(b.nom, 'fr'));
	});
	const sansTaux = $derived(!ref.reglages.taux_horaire && ref.clients.every((c) => !c.taux_horaire));
</script>

<section class="carte">
	<div class="filtres">
		<div><label for="st-du">Du</label><input id="st-du" type="date" bind:value={du} /></div>
		<div><label for="st-au">Au</label><input id="st-au" type="date" bind:value={au} /></div>
		<div>
			<label for="st-client">Client</label>
			<select id="st-client" bind:value={clientId}>
				<option value="">Tous les clients</option>
				{#each clientsActifs() as c (c.id)}<option value={c.id}>{c.nom}</option>{/each}
			</select>
		</div>
	</div>

	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if chargement && !lignes.length}
		<p class="doux">Chargement…</p>
	{:else if !lignes.length}
		<p class="doux">Aucun temps rattaché à une tâche sur cette période.</p>
	{:else}
		<div class="defile">
			<table>
				<thead>
					<tr>
						<th scope="col">Tâche</th>
						<th scope="col" class="nb">Réalisées</th>
						<th scope="col" class="nb">Temps moyen</th>
						{#if !sansTaux}<th scope="col" class="nb">Montant moyen</th>{/if}
						<th scope="col" class="nb">Plus court</th>
						<th scope="col" class="nb">Plus long</th>
						<th scope="col" class="nb">Temps total</th>
						{#if !sansTaux}<th scope="col" class="nb">Montant total</th>{/if}
						{#if !clientId}<th scope="col" class="nb">Clients</th>{/if}
					</tr>
				</thead>
				<tbody>
					{#each lignes as l (l.nom)}
						<tr>
							<th scope="row">{l.nom}</th>
							<td class="nb">{l.nombre}</td>
							<td class="nb fort">{hm(l.minutes / l.nombre)}</td>
							{#if !sansTaux}<td class="nb fort">{euros(l.montant / l.nombre)}</td>{/if}
							<td class="nb">{hm(l.min)}</td>
							<td class="nb">{hm(l.max)}</td>
							<td class="nb">{hm(l.minutes)}</td>
							{#if !sansTaux}<td class="nb">{euros(l.montant)}</td>{/if}
							{#if !clientId}<td class="nb">{l.clients.size}</td>{/if}
						</tr>
					{/each}
				</tbody>
			</table>
		</div>
	{/if}
</section>

<style>
	.filtres {
		display: flex;
		flex-wrap: wrap;
		gap: 0.75rem 1rem;
		margin-bottom: 1rem;
	}
	.filtres > div {
		display: flex;
		flex-direction: column;
		gap: 0.3rem;
		min-width: 10rem;
	}
	.defile {
		overflow-x: auto;
	}
	table {
		width: 100%;
		border-collapse: collapse;
		font-size: 0.92rem;
	}
	th,
	td {
		padding: 0.55rem 0.6rem;
		border-bottom: 1px solid var(--bord);
		text-align: left;
		white-space: nowrap;
	}
	thead th {
		color: var(--texte-doux);
		font-weight: 600;
		font-size: 0.82rem;
	}
	tbody th {
		font-weight: 600;
		white-space: normal;
	}
	.nb {
		text-align: right;
		font-variant-numeric: tabular-nums;
	}
	.fort {
		font-weight: 700;
		color: var(--petrole);
	}
</style>
