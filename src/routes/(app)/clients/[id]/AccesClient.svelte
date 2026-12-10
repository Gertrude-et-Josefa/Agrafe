<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { taches } from '#lib/taches.svelte.js';
	import { acces, accesDuClient, chargerAcces, creerAcces, modifierAcces, supprimerAcces, ouvrirAcces, TYPES_ACCES } from '#lib/acces.svelte.js';

	/** @type {{ client: any, entreprises: any[] }} */
	let { client, entreprises } = $props();

	let erreur = $state('');
	/** @type {string | null} accès dont on choisit les tâches */
	let choixTaches = $state(null);
	/** @type {string | null} */
	let copie = $state(null);

	$effect(() => {
		taches.espaceId;
		chargerAcces();
	});

	const liste = $derived(accesDuClient(client.id));
	const catalogue = $derived(taches.catalogue.filter((c) => !c.archived_at && !c.deleted_at).sort((a, b) => a.nom.localeCompare(b.nom, 'fr')));

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** Ajoute https:// si oublié @param {string} v */
	const adresse = (v) => {
		const t = v.trim();
		return !t || /^https?:\/\//i.test(t) ? t : `https://${t}`;
	};

	/** @param {any} a @param {string} champ @param {any} v */
	function maj(a, champ, v) {
		const valeur = champ === 'url' ? adresse(v) : typeof v === 'string' ? v.trim() || null : v;
		if (champ === 'url' && !valeur) return;
		if (champ === 'type' && !valeur) return;
		if ((a[champ] ?? null) === valeur) return;
		agir(() => modifierAcces(a, { [champ]: valeur }));
	}

	/** @param {any} a @param {string} catId */
	function basculerTache(a, catId) {
		const cats = a.catalogues ?? [];
		agir(() => modifierAcces(a, { catalogues: cats.includes(catId) ? cats.filter((/** @type {string} */ x) => x !== catId) : [...cats, catId] }));
	}

	let nouveau = $state({ type: '', url: '' });
	function ajouter() {
		const url = adresse(nouveau.url);
		if (!nouveau.type.trim() || !url) return;
		agir(async () => {
			await creerAcces(client.id, { type: nouveau.type.trim(), url });
			nouveau = { type: '', url: '' };
		});
	}

	/** @param {any} a */
	function ouvrir(a) {
		if (ouvrirAcces(a)) {
			copie = a.id;
			setTimeout(() => copie === a.id && (copie = null), 2500);
		}
	}
</script>

<datalist id="types-acces">
	{#each TYPES_ACCES as t (t)}<option value={t}></option>{/each}
</datalist>

{#if !acces.disponible}
	<p class="message erreur">Liens : la base n'est pas encore à jour (migration 28 à passer dans Supabase).</p>
{:else}
	<section class="carte">
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		<div class="defile">
			<table>
				<thead>
					<tr>
						<th scope="col">Type</th>
						{#if entreprises.length > 1}<th scope="col">Entreprise</th>{/if}
						<th scope="col">Lien</th>
						<th scope="col">Identifiant</th>
						<th scope="col">Tâches</th>
						<th scope="col"><span class="visuellement-cache">Actions</span></th>
					</tr>
				</thead>
				<tbody>
					{#each liste as a (a.id)}
						<tr>
							<td><label for="t-{a.id}" class="visuellement-cache">Type</label><input id="t-{a.id}" list="types-acces" value={a.type} onchange={(e) => maj(a, 'type', e.currentTarget.value)} /></td>
							{#if entreprises.length > 1}
								<td>
									<label for="e-{a.id}" class="visuellement-cache">Entreprise</label>
									<select id="e-{a.id}" value={a.entreprise_id ?? ''} onchange={(e) => maj(a, 'entreprise_id', e.currentTarget.value || null)}>
										<option value="">Toutes</option>
										{#each entreprises as e (e.id)}<option value={e.id}>{e.nom}</option>{/each}
									</select>
								</td>
							{/if}
							<td><label for="u-{a.id}" class="visuellement-cache">Lien</label><input id="u-{a.id}" type="text" inputmode="url" value={a.url} onchange={(e) => maj(a, 'url', e.currentTarget.value)} /></td>
							<td><label for="i-{a.id}" class="visuellement-cache">Identifiant</label><input id="i-{a.id}" autocomplete="off" value={a.identifiant ?? ''} onchange={(e) => maj(a, 'identifiant', e.currentTarget.value)} /></td>
							<td class="taches-cell">
								<div class="pastilles">
									{#each a.catalogues ?? [] as id (id)}
										{@const c = taches.catalogue.find((x) => x.id === id)}
										{#if c}<span class="pastille">{c.nom}<button type="button" aria-label="Retirer {c.nom}" onclick={() => basculerTache(a, id)}>×</button></span>{/if}
									{/each}
									<button type="button" class="ajout-tache" aria-expanded={choixTaches === a.id} onclick={() => (choixTaches = choixTaches === a.id ? null : a.id)}>+ Tâche</button>
								</div>
								{#if choixTaches === a.id}
									<div class="choix" role="group" aria-label="Tâches">
										{#each catalogue as c (c.id)}
											<label class="case"><input type="checkbox" checked={(a.catalogues ?? []).includes(c.id)} onchange={() => basculerTache(a, c.id)} /> {c.nom}</label>
										{/each}
									</div>
								{/if}
							</td>
							<td class="actions">
								<button type="button" class="bouton secondaire petit" onclick={() => ouvrir(a)}>{copie === a.id ? 'Identifiant copié' : 'Ouvrir'}</button>
								<button type="button" class="icone" aria-label="Supprimer ce lien" title="Supprimer" onclick={() => confirm(`Supprimer le lien « ${a.type} » ?`) && agir(() => supprimerAcces(a))}>
									<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
								</button>
							</td>
						</tr>
					{/each}
				</tbody>
			</table>
		</div>
		<form class="nouveau" onsubmit={(e) => (e.preventDefault(), ajouter())}>
			<label for="nv-type" class="visuellement-cache">Type</label>
			<input id="nv-type" list="types-acces" bind:value={nouveau.type} placeholder="Type" />
			<label for="nv-url" class="visuellement-cache">Lien</label>
			<input id="nv-url" type="text" inputmode="url" bind:value={nouveau.url} placeholder="https://" />
			<button type="submit" class="bouton" disabled={!nouveau.type.trim() || !nouveau.url.trim()}>Ajouter</button>
		</form>
	</section>
{/if}

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	.defile {
		position: relative;
		overflow-x: auto;
	}
	table {
		width: 100%;
		border-collapse: collapse;
	}
	th {
		text-align: left;
		font-size: 0.8rem;
		font-weight: 600;
		color: var(--texte-doux);
		padding: 0 0.4rem 0.5rem;
		border-bottom: 1px solid var(--bord);
	}
	td {
		padding: 0.45rem 0.4rem;
		border-bottom: 1px solid var(--bord);
		vertical-align: top;
	}
	td input,
	td select {
		padding: 0.45rem 0.6rem;
		min-width: 8rem;
	}
	.taches-cell {
		min-width: 12rem;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.3rem;
		align-items: center;
	}
	.pastille {
		display: inline-flex;
		align-items: center;
		gap: 0.2rem;
		padding: 0.15rem 0.3rem 0.15rem 0.6rem;
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
		font-size: 0.82rem;
		font-weight: 600;
	}
	.pastille button {
		border: 0;
		background: none;
		cursor: pointer;
		color: var(--petrole);
		font-size: 1rem;
		line-height: 1;
	}
	.ajout-tache {
		font: inherit;
		font-size: 0.82rem;
		padding: 0.15rem 0.6rem;
		border-radius: 999px;
		border: 1px dashed var(--bord);
		background: none;
		color: var(--petrole);
		cursor: pointer;
	}
	.choix .case {
		display: flex;
		align-items: center;
		gap: 0.45rem;
		font-weight: 400;
		margin: 0;
	}
	.choix input {
		flex: none;
		width: 1.1rem;
		min-width: 0;
		height: 1.1rem;
		padding: 0;
	}
	.choix {
		margin-top: 0.4rem;
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
		max-height: 12rem;
		overflow-y: auto;
		padding: 0.4rem 0.6rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
	}
	.actions {
		white-space: nowrap;
	}
	.actions .icone {
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
		vertical-align: middle;
	}
	.nouveau {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		margin-top: 0.9rem;
	}
	.nouveau input {
		flex: 1 1 12rem;
		width: auto;
	}
</style>
