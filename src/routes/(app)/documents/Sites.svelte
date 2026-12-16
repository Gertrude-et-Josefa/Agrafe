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
</script>

{#if !acces.sitesDisponibles}
	<p class="message erreur">Sites : la base n'est pas encore à jour (migration 29 à passer dans Supabase).</p>
{:else}
	<section class="carte">
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		{#if acces.sites.length}
			<div class="defile">
				<table>
					<thead>
						<tr><th scope="col">Site</th><th scope="col">Lien</th><th scope="col">Découle de</th><th scope="col">Tâches</th><th scope="col"><span class="visuellement-cache">Supprimer</span></th></tr>
					</thead>
					<tbody>
						{#each acces.sites as s (s.id)}
							<tr>
								<td><label for="st-{s.id}" class="visuellement-cache">Site</label><input id="st-{s.id}" value={s.type} onchange={(e) => maj(s, 'type', e.currentTarget.value)} /></td>
								<td><label for="su-{s.id}" class="visuellement-cache">Lien</label><input id="su-{s.id}" type="text" inputmode="url" value={s.url} onchange={(e) => maj(s, 'url', e.currentTarget.value)} /></td>
								<td>
									<label for="sp-{s.id}" class="visuellement-cache">Découle de</label>
									<select id="sp-{s.id}" value={s.parent_id ?? ''} onchange={(e) => agir(() => modifierSite(s, { parent_id: e.currentTarget.value || null }))}>
										<option value=""></option>
										{#each acces.sites.filter((x) => x.id !== s.id && !x.parent_id && !acces.sites.some((y) => y.parent_id === s.id)) as p (p.id)}
											<option value={p.id}>{p.type}</option>
										{/each}
									</select>
								</td>
								<td class="taches-cell">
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
								</td>
								<td class="actions">
									<button type="button" class="icone" aria-label="Supprimer {s.type}" title="Supprimer" onclick={async () => (await confirmer(`Supprimer le site « ${s.type} » ? Les identifiants saisis dans les fiches clients partent avec lui.`)) && agir(() => supprimerSite(s))}>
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
			<label for="ns-type" class="visuellement-cache">Site</label>
			<input id="ns-type" bind:value={nouveau.type} placeholder="Site" />
			<label for="ns-url" class="visuellement-cache">Lien</label>
			<input id="ns-url" type="text" inputmode="url" bind:value={nouveau.url} placeholder="https://" />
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
	td input {
		padding: 0.45rem 0.6rem;
		min-width: 9rem;
	}
	.taches-cell {
		min-width: 14rem;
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
	.actions .icone {
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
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
