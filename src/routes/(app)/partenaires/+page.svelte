<script>
	import { page } from '$app/state';
	import { messageErreur } from '#lib/erreurs.js';
	import ChampFiche from '#lib/ChampFiche.svelte';
	import { ref, clientsActifs, nomClient } from '#lib/referentiel.svelte.js';
	import {
		fiches,
		nomContact,
		nomOrganisme,
		clientsDuContact,
		creerContact,
		creerOrganisme,
		modifier,
		mettreALaCorbeille,
		lierClient,
		delierClient
	} from '#lib/fiches.svelte.js';

	let recherche = $state('');
	/** @type {string | null} */
	let choisi = $state(page.url.searchParams.get('contact'));
	let erreur = $state('');
	let nouveau = $state(false);
	let saisie = $state({ prenom: '', nom: '', organisme: '', clients: /** @type {string[]} */ ([]) });
	let lien = $state({ client: '', contexte: '' });
	let organismeLibre = $state('');

	const reseau = $derived(
		fiches.contacts
			.filter((c) => c.reseau && !c.archived_at)
			.filter((c) =>
				`${nomContact(c)} ${nomOrganisme(c.organisme_id)} ${clientsDuContact(c.id).map((l) => nomClient(l.client_id)).join(' ')}`
					.toLowerCase()
					.includes(recherche.trim().toLowerCase())
			)
	);
	const contact = $derived(fiches.contacts.find((c) => c.id === choisi) ?? null);

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** Organisme choisi dans la liste, ou créé s'il n'existe pas @param {string} nom */
	async function organismeDe(nom) {
		const n = nom.trim();
		if (!n) return null;
		const connu = fiches.organismes.find((o) => o.nom.trim().toLowerCase() === n.toLowerCase());
		return (connu ?? (await creerOrganisme(n))).id;
	}

	async function creer() {
		if (!saisie.nom.trim()) return;
		await agir(async () => {
			const organisme_id = await organismeDe(saisie.organisme);
			const c = await creerContact({ prenom: saisie.prenom.trim() || null, nom: saisie.nom.trim(), organisme_id, reseau: true });
			for (const cl of saisie.clients) await lierClient(c.id, cl);
			saisie = { prenom: '', nom: '', organisme: '', clients: [] };
			nouveau = false;
			choisi = c.id;
		});
	}

	/** @param {string} colonne @param {any} v */
	function maj(colonne, v) {
		if (!contact) return;
		agir(() => modifier('contacts', contact.id, { [colonne]: v === '' ? null : v }));
	}

	function changerOrganisme() {
		if (!contact) return;
		agir(async () => {
			await modifier('contacts', contact.id, { organisme_id: await organismeDe(organismeLibre) });
		});
	}

	async function lier() {
		if (!contact || !lien.client) return;
		await agir(async () => {
			await lierClient(contact.id, lien.client, lien.contexte);
			lien = { client: '', contexte: '' };
		});
	}

	function retirer() {
		if (!contact || !confirm(`Supprimer « ${nomContact(contact)} » ? Il part dans la corbeille pendant 30 jours.`)) return;
		agir(async () => {
			await mettreALaCorbeille('contacts', contact.id);
			choisi = null;
		});
	}

	$effect(() => {
		organismeLibre = contact ? nomOrganisme(contact.organisme_id) : '';
	});
</script>

<div class="entete">
	<h1>Partenaires</h1>
	<button class="bouton" onclick={() => ((nouveau = true), (choisi = null))}>+ Nouveau contact</button>
</div>

{#if !fiches.disponible}
	<p class="message erreur">Partenaires : la base n'est pas encore à jour (migration 10 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	<div class="deux-colonnes" class:fiche-ouverte={contact || nouveau}>
		<div class="liste-col">
			<label for="p-rech" class="visuellement-cache">Rechercher</label>
			<input id="p-rech" type="search" bind:value={recherche} placeholder="Rechercher" />
			<ul class="liste">
				{#each reseau as c (c.id)}
					<li>
						<button class:actif={c.id === choisi} onclick={() => ((choisi = c.id), (nouveau = false))}>
							<strong>{nomContact(c)}</strong>
							{#if nomOrganisme(c.organisme_id)}<span>{nomOrganisme(c.organisme_id)}</span>{/if}
						</button>
					</li>
				{:else}
					<li class="vide">Aucun contact.</li>
				{/each}
			</ul>
		</div>

		{#if nouveau}
			<section class="carte">
				<h2>Nouveau contact</h2>
				<form onsubmit={(e) => (e.preventDefault(), creer())}>
					<div class="deux">
						<div><label for="n-prenom">Prénom</label><input id="n-prenom" bind:value={saisie.prenom} /></div>
						<div><label for="n-nom">Nom</label><input id="n-nom" bind:value={saisie.nom} required /></div>
					</div>
					<label for="n-org">Organisme</label>
					<input id="n-org" bind:value={saisie.organisme} list="organismes" />
					<fieldset>
						<legend>Clients liés</legend>
						<div class="cases">
							{#each clientsActifs() as cl (cl.id)}
								<label class="case">
									<input type="checkbox" checked={saisie.clients.includes(cl.id)} onchange={() => (saisie.clients = saisie.clients.includes(cl.id) ? saisie.clients.filter((x) => x !== cl.id) : [...saisie.clients, cl.id])} />
									{cl.nom}
								</label>
							{/each}
						</div>
					</fieldset>
					<div class="actions">
						<span class="espace"></span>
						<button type="button" class="bouton secondaire" onclick={() => (nouveau = false)}>Fermer</button>
						<button type="submit" class="bouton" disabled={!saisie.nom.trim()}>Créer</button>
					</div>
				</form>
			</section>
		{:else if contact}
			<section class="carte">
				<button class="lien retour" onclick={() => (choisi = null)}>← Liste</button>
				<h2>{nomContact(contact)}</h2>
				<div class="deux">
					<ChampFiche champ={{ id: 'prenom', nom: 'Prénom', type: 'texte' }} valeur={contact.prenom} onsave={(v) => maj('prenom', v)} />
					<ChampFiche champ={{ id: 'nom', nom: 'Nom', type: 'texte' }} valeur={contact.nom} onsave={(v) => v && maj('nom', v)} />
					<div>
						<label for="c-org">Organisme</label>
						<input id="c-org" bind:value={organismeLibre} list="organismes" onchange={changerOrganisme} />
					</div>
					<ChampFiche champ={{ id: 'fonction', nom: 'Fonction', type: 'texte' }} valeur={contact.fonction} onsave={(v) => maj('fonction', v)} />
					<ChampFiche champ={{ id: 'telephone', nom: 'Téléphone', type: 'telephone' }} valeur={contact.telephone} onsave={(v) => maj('telephone', v)} />
					<ChampFiche champ={{ id: 'email', nom: 'E-mail', type: 'email' }} valeur={contact.email} onsave={(v) => maj('email', v)} />
				</div>
				<ChampFiche champ={{ id: 'note', nom: 'Note', type: 'texte_long' }} valeur={contact.note} onsave={(v) => maj('note', v)} />

				<h3>Clients liés</h3>
				<ul class="liens">
					{#each clientsDuContact(contact.id) as l (l.client_id)}
						<li>
							<a href="/clients/{l.client_id}">{nomClient(l.client_id)}</a>
							{#if l.contexte}<span class="doux">{l.contexte}</span>{/if}
							<button class="lien danger" onclick={() => agir(() => delierClient(contact.id, l.client_id))}>Retirer</button>
						</li>
					{/each}
				</ul>
				<form class="lier" onsubmit={(e) => (e.preventDefault(), lier())}>
					<label for="l-cli" class="visuellement-cache">Client</label>
					<select id="l-cli" bind:value={lien.client}>
						<option value="">Lier un client</option>
						{#each clientsActifs().filter((cl) => !clientsDuContact(contact.id).some((l) => l.client_id === cl.id)) as cl (cl.id)}
							<option value={cl.id}>{cl.nom}</option>
						{/each}
					</select>
					<label for="l-ctx" class="visuellement-cache">Contexte</label>
					<input id="l-ctx" bind:value={lien.contexte} placeholder="Contexte" />
					<button class="bouton secondaire" type="submit" disabled={!lien.client}>Lier</button>
				</form>
				<div class="actions">
					<button class="lien danger" onclick={retirer}>Supprimer</button>
				</div>
			</section>
		{/if}
	</div>
	<datalist id="organismes">
		{#each fiches.organismes as o (o.id)}<option value={o.nom}></option>{/each}
	</datalist>
{/if}

<style>
	.entete {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 1rem;
		margin-bottom: 1rem;
	}
	h1 {
		margin: 0;
	}
	.deux-colonnes {
		display: flex;
		flex-wrap: wrap;
		gap: 1.25rem;
		align-items: flex-start;
	}
	.liste-col {
		flex: 1 1 260px;
		max-width: 340px;
	}
	.liste {
		list-style: none;
		padding: 0;
		margin: 0.75rem 0 0;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.liste button {
		width: 100%;
		display: flex;
		flex-direction: column;
		text-align: left;
		font: inherit;
		padding: 0.7rem 0.9rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.liste button.actif {
		border-color: var(--corail);
	}
	.liste span,
	.doux,
	.vide {
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.carte {
		flex: 999 1 420px;
		min-width: 0;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 0.9rem;
	}
	.carte form {
		display: block;
	}
	h2 {
		margin: 0;
	}
	h3 {
		margin: 0.5rem 0 0;
		font-size: 1rem;
	}
	.deux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0.9rem 1rem;
	}
	.deux label {
		margin-top: 0;
	}
	fieldset {
		border: 0;
		padding: 0;
		margin: 1rem 0 0;
	}
	legend {
		font-weight: 600;
		font-size: 0.9rem;
		margin-bottom: 0.35rem;
	}
	.cases {
		max-height: 14rem;
		overflow: auto;
	}
	.case {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		font-weight: 400;
		margin: 0.3rem 0;
	}
	.liens {
		list-style: none;
		padding: 0;
		margin: 0;
	}
	.liens li {
		display: flex;
		flex-wrap: wrap;
		gap: 0.6rem;
		align-items: baseline;
		padding: 0.3rem 0;
	}
	.liens a {
		color: var(--petrole);
		font-weight: 600;
	}
	.lier {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
	.lier select,
	.lier input {
		flex: 1 1 10rem;
		width: auto;
	}
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
		margin-top: 0.5rem;
	}
	.espace {
		flex: 1;
	}
	.danger {
		color: var(--erreur);
	}
	.retour {
		display: none;
		align-self: flex-start;
	}
	/* Téléphone : la liste, ou la fiche ouverte */
	@media (max-width: 700px) {
		.fiche-ouverte .liste-col {
			display: none;
		}
		.liste-col {
			max-width: none;
		}
		.retour {
			display: inline;
		}
	}
</style>
