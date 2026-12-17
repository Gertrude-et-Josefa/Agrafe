<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { taches } from '#lib/taches.svelte.js';
	import { acces, chargerAcces, creerSite, modifierSite, supprimerSite } from '#lib/acces.svelte.js';

	let erreur = $state('');
	/** @type {string | null} */
	let choixTaches = $state(null);

	$effect(() => {
		taches.espaceId;
		chargerAcces();
	});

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
	/** @param {string} v */
	const adresse = (v) => {
		const t = v.trim();
		return !t || /^https?:\/\//i.test(t) ? t : `https://${t}`;
	};
	/** @param {any} s @param {string} champ @param {string} v */
	function maj(s, champ, v) {
		const valeur = champ === 'url' ? adresse(v) : v.trim();
		if (!valeur || s[champ] === valeur) return;
		agir(() => modifierSite(s, { [champ]: valeur }));
	}
	/** @param {any} s @param {string} catId */
	function basculer(s, catId) {
		const cats = s.catalogues ?? [];
		agir(() => modifierSite(s, { catalogues: cats.includes(catId) ? cats.filter((/** @type {string} */ x) => x !== catId) : [...cats, catId] }));
	}
	let nouveau = $state({ type: '', url: '' });
	function ajouter() {
		const url = adresse(nouveau.url);
		if (!nouveau.type.trim() || !url) return;
		agir(async () => {
			await creerSite({ type: nouveau.type.trim(), url });
			nouveau = { type: '', url: '' };
		});
	}
	// Liens qui découlent d'un site principal
	/** @type {string | null} site principal dont on ajoute un lien */
	let ajoutSous = $state(null);
	let enfant = $state({ type: '', url: '' });
	/** @param {any} parent */
	function ajouterEnfant(parent) {
		const url = adresse(enfant.url);
		if (!enfant.type.trim() || !url) return;
		agir(async () => {
			await creerSite({ type: enfant.type.trim(), url, parent_id: parent.id });
			enfant = { type: '', url: '' };
			ajoutSous = null;
		});
	}
	const principaux = $derived(acces.sites.filter((x) => !x.parent_id || !acces.sites.some((p) => p.id === x.parent_id)));
	const enfantsDe = (/** @type {string} */ id) => acces.sites.filter((x) => x.parent_id === id);
</script>

{#snippet ligne(/** @type {any} */ s, /** @type {boolean} */ secondaire)}
	<div class="ligne" class:secondaire>
		<div class="champs">
			<label for="st-{s.id}" class="visuellement-cache">Site</label>
			<input id="st-{s.id}" class="nom" value={s.type} onchange={(e) => maj(s, 'type', e.currentTarget.value)} />
			<label for="su-{s.id}" class="visuellement-cache">Lien</label>
			<input id="su-{s.id}" type="text" inputmode="url" value={s.url} onchange={(e) => maj(s, 'url', e.currentTarget.value)} />
			<button type="button" class="icone" aria-label="Supprimer {s.type}" title="Supprimer" onclick={async () => (await confirmer(`Supprimer le site « ${s.type} » ? Les identifiants saisis dans les fiches clients partent avec lui.`)) && agir(() => supprimerSite(s))}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
			</button>
		</div>
		<div class="pastilles">
			{#each s.catalogues ?? [] as id (id)}
				{@const c = taches.catalogue.find((x) => x.id === id)}
				{#if c}<span class="pastille">{c.nom}<button type="button" aria-label="Retirer {c.nom}" onclick={() => basculer(s, id)}>×</button></span>{/if}
			{/each}
			<button type="button" class="ajout-tache" aria-expanded={choixTaches === s.id} onclick={() => (choixTaches = choixTaches === s.id ? null : s.id)}>+ Tâche</button>
		</div>
		{#if choixTaches === s.id}
			<div class="choix" role="group" aria-label="Tâches">
				{#each catalogue as c (c.id)}
					<label class="case"><input type="checkbox" checked={(s.catalogues ?? []).includes(c.id)} onchange={() => basculer(s, c.id)} /> {c.nom}</label>
				{/each}
			</div>
		{/if}
	</div>
{/snippet}

{#if !acces.sitesDisponibles}
	<p class="message erreur">Sites : la base n'est pas encore à jour (migration 29 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	<div class="sites">
		{#each principaux as p (p.id)}
			<section class="carte">
				{@render ligne(p, false)}
				{#if enfantsDe(p.id).length || ajoutSous === p.id}
					<div class="enfants">
						{#each enfantsDe(p.id) as s (s.id)}{@render ligne(s, true)}{/each}
						{#if ajoutSous === p.id}
							<form class="nouveau secondaire" onsubmit={(e) => (e.preventDefault(), ajouterEnfant(p))}>
								<label for="ne-type-{p.id}" class="visuellement-cache">Site</label>
								<!-- svelte-ignore a11y_autofocus -->
								<input id="ne-type-{p.id}" bind:value={enfant.type} placeholder="Site" autofocus />
								<label for="ne-url-{p.id}" class="visuellement-cache">Lien</label>
								<input id="ne-url-{p.id}" type="text" inputmode="url" bind:value={enfant.url} placeholder="https://" />
								<button type="button" class="lien" onclick={() => (ajoutSous = null)}>Annuler</button>
								<button type="submit" class="bouton" disabled={!enfant.type.trim() || !enfant.url.trim()}>Ajouter</button>
							</form>
						{/if}
					</div>
				{/if}
				{#if ajoutSous !== p.id}
					<button type="button" class="ajout-enfant" onclick={() => ((ajoutSous = p.id), (enfant = { type: '', url: '' }))}>+ Lien qui en découle</button>
				{/if}
			</section>
		{/each}

		<section class="carte">
			<form class="nouveau" onsubmit={(e) => (e.preventDefault(), ajouter())}>
				<label for="ns-type" class="visuellement-cache">Site</label>
				<input id="ns-type" bind:value={nouveau.type} placeholder="Nouveau site" />
				<label for="ns-url" class="visuellement-cache">Lien</label>
				<input id="ns-url" type="text" inputmode="url" bind:value={nouveau.url} placeholder="https://" />
				<button type="submit" class="bouton" disabled={!nouveau.type.trim() || !nouveau.url.trim()}>Ajouter</button>
			</form>
		</section>
	</div>
{/if}

<style>
	.sites {
		display: flex;
		flex-direction: column;
		gap: 0.9rem;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	.ligne {
		display: flex;
		flex-direction: column;
		gap: 0.5rem;
	}
	.champs {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.5rem;
	}
	.champs input {
		flex: 2 1 14rem;
		width: auto;
		padding: 0.45rem 0.6rem;
	}
	.champs input.nom {
		flex: 1 1 9rem;
		font-weight: 700;
	}
	.enfants {
		display: flex;
		flex-direction: column;
		gap: 0.75rem;
		margin: 0.9rem 0 0 0.6rem;
		padding-left: 1rem;
		border-left: 3px solid var(--citron);
	}
	.secondaire .champs input.nom {
		font-weight: 600;
	}
	.ajout-enfant {
		margin-top: 0.8rem;
		font: inherit;
		font-size: 0.85rem;
		padding: 0.3rem 0.8rem;
		border-radius: 999px;
		border: 1px dashed var(--bord);
		background: none;
		color: var(--petrole);
		cursor: pointer;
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
	.choix {
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
		max-height: 12rem;
		overflow-y: auto;
		padding: 0.4rem 0.6rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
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
	.icone {
		flex: none;
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.nouveau {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.5rem;
	}
	.nouveau input {
		flex: 1 1 12rem;
		width: auto;
	}
</style>
