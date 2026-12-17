<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { taches } from '#lib/taches.svelte.js';
	import { acces, accesDuClient, chargerAcces, creerAcces, modifierAcces, supprimerAcces, ouvrirAcces } from '#lib/acces.svelte.js';
	import { goto } from '$app/navigation';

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

	// Liens libres (sans site) et identifiants par site
	const liste = $derived(accesDuClient(client.id).filter((a) => !a.site_id));
	/** @param {string} siteId */
	const lignesSite = (siteId) => accesDuClient(client.id).filter((a) => a.site_id === siteId);
	// Sites principaux, et sites secondaires rangés sous leur principal
	const principaux = $derived(acces.sites.filter((x) => !x.parent_id || !acces.sites.some((p) => p.id === x.parent_id)));
	/** @param {string} id */
	const secondaires = (id) => acces.sites.filter((x) => x.parent_id === id);
	/** Lignes d'un site secondaire : une par identifiant du site principal (repris par défaut),
	 * plus les identifiants propres qui ne correspondent à aucune
	 * @param {any} site @param {any} enfant */
	function lignesEnfant(site, enfant) {
		const parents = lignesSite(site.id);
		const propres = lignesSite(enfant.id);
		const base = (parents.length ? parents : [null]).map((p) => ({ p, a: propres.find((x) => (x.entreprise_id ?? null) === (p?.entreprise_id ?? null)) ?? null }));
		const autres = propres.filter((x) => !base.some((b) => b.a === x)).map((a) => ({ p: null, a }));
		return [...base, ...autres];
	}
	/** Identifiant propre d'un site secondaire ; vide = on reprend celui du site principal
	 * @param {any} enfant @param {any} p ligne du principal @param {any} a ligne propre @param {string} v */
	function majEnfant(enfant, p, a, v) {
		const valeur = v.trim() || null;
		if (a) {
			if (!valeur) return void agir(() => supprimerAcces(a));
			if (a.identifiant !== valeur) agir(() => modifierAcces(a, { identifiant: valeur }));
			return;
		}
		if (!valeur || valeur === (p?.identifiant ?? null)) return;
		agir(() => creerAcces(client.id, { site_id: enfant.id, entreprise_id: p?.entreprise_id ?? null, identifiant: valeur }));
	}
	/** @param {any} enfant @param {any} p @param {any} a @param {string} cle */
	function ouvrirEnfant(enfant, p, a, cle) {
		if (ouvrirAcces({ site_id: enfant.id, url: enfant.url, identifiant: a?.identifiant ?? p?.identifiant ?? null })) {
			copie = cle;
			setTimeout(() => copie === cle && (copie = null), 2500);
		}
	}
	const nomEntreprise = (/** @type {string | null} */ id) => entreprises.find((e) => e.id === id)?.nom ?? '';
	/** sites pour lesquels on a demandé une ligne de plus @type {Record<string, number>} */
	let enPlus = $state({});

	/** Identifiant (ou entreprise) saisi sur une ligne de site : crée l'accès s'il n'existe pas encore
	 * @param {any} site @param {any} a @param {string} champ @param {any} v */
	function majSite(site, a, champ, v) {
		const valeur = typeof v === 'string' ? v.trim() || null : v;
		if (a) {
			if ((a[champ] ?? null) === valeur) return;
			if (champ === 'identifiant' && !valeur && !a.entreprise_id) return void agir(() => supprimerAcces(a));
			return void agir(() => modifierAcces(a, { [champ]: valeur }));
		}
		if (!valeur) return;
		agir(async () => {
			await creerAcces(client.id, { site_id: site.id, [champ]: valeur });
			if (enPlus[site.id]) enPlus[site.id]--;
		});
	}
	/** @param {any} site @param {any} a */
	function ouvrirSite(site, a) {
		if (ouvrirAcces(a ?? { site_id: site.id, url: site.url })) {
			copie = a?.id ?? null;
			setTimeout(() => copie === a?.id && (copie = null), 2500);
		}
	}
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

{#if !acces.disponible}
	<p class="message erreur">Liens : la base n'est pas encore à jour (migration 28 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	{#if acces.sitesDisponibles}
		<section class="carte">
			<h2>Sites</h2>
			{#if acces.sites.length}
				<ul class="sites">
					{#each principaux as site (site.id)}
						{@const lignes = [...lignesSite(site.id), ...Array.from({ length: (lignesSite(site.id).length ? 0 : 1) + (enPlus[site.id] ?? 0) }, () => null)]}
						<li class="site">
							<div class="site-tete">
								<a class="site-nom" href={site.url} target="_blank" rel="noopener">{site.type}</a>
								<button type="button" class="lien plus-ligne" onclick={() => (enPlus[site.id] = (enPlus[site.id] ?? 0) + 1)} title="Un autre identifiant (autre entreprise)">+ identifiant</button>
							</div>
							{#each lignes as a, i (a?.id ?? `v${i}`)}
								<div class="site-ligne">
									<label for="si-{site.id}-{i}" class="visuellement-cache">Identifiant {site.type}</label>
									<input id="si-{site.id}-{i}" autocomplete="off" placeholder="Identifiant" value={a?.identifiant ?? ''} onchange={(e) => majSite(site, a, 'identifiant', e.currentTarget.value)} />
									{#if entreprises.length > 1}
										<label for="se-{site.id}-{i}" class="visuellement-cache">Entreprise</label>
										<select id="se-{site.id}-{i}" value={a?.entreprise_id ?? ''} onchange={(e) => majSite(site, a, 'entreprise_id', e.currentTarget.value || null)}>
											<option value="">Toutes</option>
											{#each entreprises as e (e.id)}<option value={e.id}>{e.nom}</option>{/each}
										</select>
									{/if}
									<button type="button" class="bouton secondaire petit" onclick={() => ouvrirSite(site, a)}>{a && copie === a.id ? 'Identifiant copié' : 'Ouvrir'}</button>
									{#if a}
										<button type="button" class="icone" aria-label="Supprimer cet identifiant" title="Supprimer" onclick={() => agir(() => supprimerAcces(a))}>
											<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
										</button>
									{/if}
								</div>
							{/each}
							{#if secondaires(site.id).length}
								<div class="enfants">
									{#each secondaires(site.id) as enfant (enfant.id)}
										{#each lignesEnfant(site, enfant) as { p, a }, j (a?.id ?? p?.id ?? `v${j}`)}
											{@const cle = `${enfant.id}-${j}`}
											<div class="enfant">
												{#if j === 0}<a class="site-nom petit" href={enfant.url} target="_blank" rel="noopener">{enfant.type}</a>{:else}<span></span>{/if}
												<div class="enfant-saisie">
													{#if entreprises.length > 1 && lignesEnfant(site, enfant).length > 1}<span class="entreprise-ligne">{nomEntreprise(a?.entreprise_id ?? p?.entreprise_id ?? null) || 'Toutes'}</span>{/if}
													<label for="sc-{cle}" class="visuellement-cache">Identifiant {enfant.type}</label>
													<input
														id="sc-{cle}"
														autocomplete="off"
														class:herite={!a}
														placeholder={p?.identifiant ?? 'Identifiant'}
														value={a?.identifiant ?? ''}
														onchange={(e) => majEnfant(enfant, p, a, e.currentTarget.value)}
													/>
												</div>
												<button type="button" class="ouvrir" aria-label="Ouvrir {enfant.type}" title={copie === cle ? 'Identifiant copié' : 'Ouvrir avec l\'identifiant copié'} onclick={() => ouvrirEnfant(enfant, p, a, cle)}>
													{#if copie === cle}
														<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 12l5 5 9-10" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" /></svg>
													{:else}
														<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
													{/if}
												</button>
											</div>
										{/each}
									{/each}
								</div>
							{/if}
						</li>
					{/each}
				</ul>
			{:else}
				<p class="vide"><button type="button" class="lien" onclick={() => goto('/personnalisation?section=sites')}>Créer les sites dans Personnalisation</button></p>
			{/if}
		</section>
	{/if}

	<section class="carte">
		<h2>Autres liens</h2>
		{#if liste.length}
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
							<td><label for="t-{a.id}" class="visuellement-cache">Type</label><input id="t-{a.id}" value={a.type} onchange={(e) => maj(a, 'type', e.currentTarget.value)} /></td>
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
								<button type="button" class="icone" aria-label="Supprimer ce lien" title="Supprimer" onclick={async () => (await confirmer(`Supprimer le lien « ${a.type} » ?`)) && agir(() => supprimerAcces(a))}>
									<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
								</button>
							</td>
						</tr>
					{/each}
				</tbody>
			</table>
		</div>
		{/if}
		<form class="nouveau" onsubmit={(e) => (e.preventDefault(), ajouter())}>
			<label for="nv-type" class="visuellement-cache">Type</label>
			<input id="nv-type" bind:value={nouveau.type} placeholder="Type" />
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
		margin-bottom: 1rem;
	}
	h2 {
		margin: 0 0 0.6rem;
		font-size: 1.05rem;
	}
	.sites {
		list-style: none;
		margin: 0;
		padding: 0;
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(min(100%, 340px), 1fr));
		gap: 0.75rem;
	}
	.site {
		border: 1px solid var(--bord);
		border-left: 4px solid var(--citron);
		border-radius: var(--rayon-champ);
		padding: 0.6rem 0.75rem;
		display: flex;
		flex-direction: column;
		gap: 0.45rem;
	}
	.site-tete {
		display: flex;
		align-items: baseline;
		justify-content: space-between;
		gap: 0.5rem;
	}
	.site-nom {
		font-weight: 700;
		color: var(--petrole);
	}
	.plus-ligne {
		font-size: 0.82rem;
	}
	.enfants {
		margin: 0.35rem 0 0 0.4rem;
		padding-left: 0.8rem;
		border-left: 2px solid var(--accent-clair);
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
	}
	.enfant {
		display: grid;
		grid-template-columns: 5.5rem minmax(0, 1fr) auto;
		align-items: center;
		gap: 0.5rem;
	}
	.enfant-saisie {
		display: flex;
		flex-direction: column;
		min-width: 0;
	}
	.enfant-saisie input {
		width: 100%;
		padding: 0.35rem 0.55rem;
	}
	.enfant-saisie .entreprise-ligne {
		font-size: 0.75rem;
	}
	.ouvrir {
		width: 2.1rem;
		height: 2.1rem;
		display: grid;
		place-items: center;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.ouvrir:hover {
		background: var(--accent-clair);
		border-color: var(--citron);
	}
	.site-nom.petit {
		font-size: 0.95rem;
	}
	.herite::placeholder {
		color: var(--texte);
		opacity: 0.75;
	}
	.entreprise-ligne {
		flex: 0 1 auto;
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.site-ligne {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem;
	}
	.site-ligne input {
		flex: 1 1 9rem;
		width: auto;
		padding: 0.45rem 0.6rem;
	}
	.site-ligne select {
		flex: 1 1 8rem;
		width: auto;
		padding: 0.45rem 0.6rem;
	}
	.site-ligne .icone {
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.vide {
		margin: 0;
		color: var(--texte-doux);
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
