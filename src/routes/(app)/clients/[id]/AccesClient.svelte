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
	/** @param {any} enfant @param {any} p @param {any} a @param {string} cle */
	function ouvrirEnfant(enfant, p, a, cle) {
		if (ouvrirAcces({ site_id: enfant.id, url: enfant.url, identifiant: a?.identifiant ?? p?.identifiant ?? null })) {
			copie = cle;
			setTimeout(() => copie === cle && (copie = null), 2500);
		}
	}
	const nomEntreprise = (/** @type {string | null} */ id) => entreprises.find((e) => e.id === id)?.nom ?? '';
	/** Un bloc par entreprise (plus « Toutes » s'il existe un identifiant commun) ; une seule entreprise : un seul bloc
	 * @param {any} site @returns {{ id: string | null, nom: string }[]} */
	function blocs(site) {
		const lignes = lignesSite(site.id);
		if (entreprises.length <= 1) return [{ id: lignes[0]?.entreprise_id ?? null, nom: '' }];
		const b = entreprises.map((e) => ({ id: e.id, nom: e.nom }));
		return lignes.some((x) => !x.entreprise_id) ? [...b, { id: null, nom: 'Toutes les entreprises' }] : b;
	}
	/** @param {string} siteId @param {string | null} entrepriseId */
	const ligneDe = (siteId, entrepriseId) => lignesSite(siteId).find((x) => (x.entreprise_id ?? null) === entrepriseId) ?? null;
	/** Identifiant d'un site principal pour une entreprise : crée, modifie ou retire la ligne
	 * @param {any} site @param {string | null} entrepriseId @param {string} v */
	function majBloc(site, entrepriseId, v) {
		const valeur = v.trim() || null;
		const a = ligneDe(site.id, entrepriseId);
		if (a) {
			if (!valeur) return void agir(() => supprimerAcces(a));
			if (a.identifiant !== valeur) agir(() => modifierAcces(a, { identifiant: valeur }));
			return;
		}
		if (valeur) agir(() => creerAcces(client.id, { site_id: site.id, entreprise_id: entrepriseId, identifiant: valeur }));
	}
	/** Identifiant propre d'un site secondaire pour une entreprise ; vide = celui du site principal
	 * @param {any} enfant @param {string | null} entrepriseId @param {string | null} herite @param {string} v */
	function majEnfantBloc(enfant, entrepriseId, herite, v) {
		const valeur = v.trim() || null;
		const a = ligneDe(enfant.id, entrepriseId);
		if (a) {
			if (!valeur || valeur === herite) return void agir(() => supprimerAcces(a));
			if (a.identifiant !== valeur) agir(() => modifierAcces(a, { identifiant: valeur }));
			return;
		}
		if (valeur && valeur !== herite) agir(() => creerAcces(client.id, { site_id: enfant.id, entreprise_id: entrepriseId, identifiant: valeur }));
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

{#snippet icone(/** @type {boolean} */ fait)}
	{#if fait}
		<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 12l5 5 9-10" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" /></svg>
	{:else}
		<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
	{/if}
{/snippet}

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
						<li class="site">
							<div class="site-tete">
								<a class="site-nom" href={site.url} target="_blank" rel="noopener">{site.type}</a>
							</div>
							{#each blocs(site) as bloc (bloc.id ?? 'toutes')}
								{@const a = ligneDe(site.id, bloc.id)}
								{@const cleP = `${site.id}-${bloc.id ?? 'toutes'}`}
								<div class="bloc" class:multi={entreprises.length > 1}>
									{#if bloc.nom}<span class="bloc-nom">{bloc.nom}</span>{/if}
									<div class="ligne-id">
										<span class="libelle-id">{site.type}</span>
										<label for="si-{cleP}" class="visuellement-cache">Identifiant {site.type} {bloc.nom}</label>
										<input id="si-{cleP}" autocomplete="off" placeholder="Identifiant" value={a?.identifiant ?? ''} onchange={(e) => majBloc(site, bloc.id, e.currentTarget.value)} />
										<button type="button" class="ouvrir" aria-label="Ouvrir {site.type}" title={copie === cleP ? 'Identifiant copié' : 'Ouvrir avec l\'identifiant copié'} onclick={() => ouvrirEnfant(site, a, null, cleP)}>
											{@render icone(copie === cleP)}
										</button>
									</div>
									{#each secondaires(site.id) as enfant (enfant.id)}
										{@const propre = ligneDe(enfant.id, bloc.id)}
										{@const cle = `${enfant.id}-${bloc.id ?? 'toutes'}`}
										<div class="ligne-id enfant">
											<a class="libelle-id" href={enfant.url} target="_blank" rel="noopener">{enfant.type}</a>
											<label for="sc-{cle}" class="visuellement-cache">Identifiant {enfant.type} {bloc.nom}</label>
											<input
												id="sc-{cle}"
												autocomplete="off"
												class:herite={!propre}
												placeholder={a?.identifiant ?? 'Identifiant'}
												value={propre?.identifiant ?? ''}
												onchange={(e) => majEnfantBloc(enfant, bloc.id, a?.identifiant ?? null, e.currentTarget.value)}
											/>
											<button type="button" class="ouvrir" aria-label="Ouvrir {enfant.type}" title={copie === cle ? 'Identifiant copié' : 'Ouvrir avec l\'identifiant copié'} onclick={() => ouvrirEnfant(enfant, a, propre, cle)}>
												{@render icone(copie === cle)}
											</button>
										</div>
									{/each}
								</div>
							{/each}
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
	.bloc {
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
	}
	.bloc.multi {
		padding: 0.6rem 0.7rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
	}
	.bloc + .bloc {
		margin-top: 0.5rem;
	}
	.bloc-nom {
		font-size: 0.8rem;
		font-weight: 700;
		color: var(--petrole);
		text-transform: uppercase;
		letter-spacing: 0.02em;
	}
	.ligne-id {
		display: grid;
		grid-template-columns: 5.5rem minmax(0, 1fr) auto;
		align-items: center;
		gap: 0.5rem;
	}
	.ligne-id input {
		width: 100%;
		padding: 0.35rem 0.55rem;
	}
	.ligne-id.enfant {
		margin-left: 0.6rem;
		padding-left: 0.7rem;
		border-left: 2px solid var(--accent-clair);
		grid-template-columns: 4.9rem minmax(0, 1fr) auto;
	}
	.libelle-id {
		font-weight: 600;
		font-size: 0.88rem;
		color: var(--petrole);
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.enfant {
		display: grid;
		grid-template-columns: 5.5rem minmax(0, 1fr) auto;
		align-items: center;
		gap: 0.5rem;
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
	.herite::placeholder {
		color: var(--texte);
		opacity: 0.75;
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
