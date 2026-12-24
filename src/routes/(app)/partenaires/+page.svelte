<script>
	import { untrack } from 'svelte';
	import ChoixOrganisme from '#lib/ChoixOrganisme.svelte';
	import SuiviCabinet from '../prestataire/SuiviCabinet.svelte';
	import { espaces } from '#lib/espace.svelte.js';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { page } from '$app/state';
	import { supabase } from '#lib/supabase.js';
	import { hm, secondes } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import ChampFiche from '#lib/ChampFiche.svelte';
	import { clientsActifs, nomClient, entreprisesDuClient } from '#lib/referentiel.svelte.js';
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

	/** @type {'contacts' | 'organismes'} */
	let onglet = $state(page.url.searchParams.get('onglet') === 'organismes' ? 'organismes' : 'contacts');
	let recherche = $state('');
	/** @type {string | null} */
	let choisi = $state(page.url.searchParams.get('contact'));
	/** @type {string | null} */
	let organismeChoisi = $state(null);
	let erreur = $state('');
	let nouveau = $state(false);
	const VIDE = { prenom: '', nom: '', fonction: '', telephone: '', email: '', organisme: '' };
	let saisie = $state({ ...VIDE, clients: /** @type {string[]} */ ([]) });
	let rechercheClient = $state('');
	let lien = $state({ ouvert: false, client: '', contexte: '' });
	let organismeLibre = $state('');
	let renommage = $state({ actif: false, prenom: '', nom: '' });
	let nouvelOrganisme = $state('');

	/** @param {any} c */
	const sousTitre = (c) => [c.fonction, nomOrganisme(c.organisme_id)].filter(Boolean).join(' · ');
	/** Client et son entreprise, pour la pastille @param {string} clientId */
	const libelleClient = (clientId) => {
		const e = entreprisesDuClient(clientId)[0]?.nom;
		return [nomClient(clientId), e].filter(Boolean).join(', ');
	};

	const reseau = $derived(
		fiches.contacts
			.filter((c) => c.reseau && !c.archived_at)
			.filter((c) =>
				`${nomContact(c)} ${sousTitre(c)} ${clientsDuContact(c.id).map((l) => nomClient(l.client_id)).join(' ')}`
					.toLowerCase()
					.includes(recherche.trim().toLowerCase())
			)
	);
	const contact = $derived(fiches.contacts.find((c) => c.id === choisi) ?? null);

	// Historique : notes, messages et temps qui citent le contact
	/** @type {{ date: string, texte: string }[]} */
	let historique = $state([]);
	$effect(() => {
		const c = contact;
		historique = [];
		if (!c) return;
		const nom = [c.prenom, c.nom].filter(Boolean).join(' ').trim();
		if (nom.length < 3) return;
		const motif = `%${nom.replace(/[%_]/g, '')}%`;
		Promise.all([
			supabase.from('suivi').select('date_suivi, texte, type, entreprise_id').eq('espace_id', c.espace_id).is('deleted_at', null).ilike('texte', motif).limit(20),
			supabase.from('temps').select('debut, fin, note').eq('espace_id', c.espace_id).is('deleted_at', null).ilike('note', motif).limit(20)
		]).then(([n, t]) => {
			if (contact?.id !== c.id) return;
			historique = [
				...(n.data ?? []).map((x) => ({ date: x.date_suivi, texte: `${x.type === 'message' ? 'Message' : 'Note'} : ${x.texte}` })),
				...(t.data ?? []).map((x) => ({ date: x.debut.slice(0, 10), texte: `Temps : ${x.note}${x.fin ? `, ${hm(secondes(x.debut, x.fin) / 60)}` : ''}` }))
			].sort((a, b) => b.date.localeCompare(a.date));
		});
	});
	const organismes = $derived(
		fiches.organismes.filter((o) => !o.archived_at && `${o.nom} ${o.type ?? ''}`.toLowerCase().includes(recherche.trim().toLowerCase()))
	);
	const organisme = $derived(fiches.organismes.find((o) => o.id === organismeChoisi) ?? null);
	const clientsProposes = $derived(clientsActifs().filter((c) => c.nom.toLowerCase().includes(rechercheClient.trim().toLowerCase())));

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
		if (!saisie.nom.trim() && !saisie.prenom.trim()) return;
		await agir(async () => {
			const organisme_id = await organismeDe(saisie.organisme);
			const c = await creerContact({
				prenom: saisie.prenom.trim() || null,
				nom: saisie.nom.trim() || null,
				fonction: saisie.fonction.trim() || null,
				telephone: saisie.telephone.trim() || null,
				email: saisie.email.trim() || null,
				organisme_id,
				reseau: true
			});
			for (const cl of saisie.clients) await lierClient(c.id, cl);
			saisie = { ...VIDE, clients: [] };
			rechercheClient = '';
			nouveau = false;
			choisi = c.id;
		});
	}

	/** @param {string} colonne @param {any} v */
	function maj(colonne, v) {
		if (!contact) return;
		agir(() => modifier('contacts', contact.id, { [colonne]: v === '' ? null : v }));
	}

	function renommer() {
		if (!contact || (!renommage.nom.trim() && !renommage.prenom.trim())) return;
		agir(async () => {
			await modifier('contacts', contact.id, { prenom: renommage.prenom.trim() || null, nom: renommage.nom.trim() || null });
			renommage.actif = false;
		});
	}

	function changerOrganisme() {
		if (!contact) return;
		agir(async () => modifier('contacts', contact.id, { organisme_id: await organismeDe(organismeLibre) }));
	}

	async function lier() {
		if (!contact || !lien.client) return;
		await agir(async () => {
			await lierClient(contact.id, lien.client, lien.contexte);
			lien = { ouvert: false, client: '', contexte: '' };
		});
	}

	async function retirer() {
		if (!contact || !(await confirmer(`Supprimer « ${nomContact(contact)} » ? Il part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			await mettreALaCorbeille('contacts', contact.id);
			choisi = null;
		});
	}

	/** @param {string} colonne @param {any} v */
	function majOrganisme(colonne, v) {
		if (!organisme || (colonne === 'nom' && !String(v).trim())) return;
		agir(() => modifier('organismes', organisme.id, { [colonne]: v === '' ? null : v }));
	}

	function ajouterOrganisme() {
		if (!nouvelOrganisme.trim()) return;
		agir(async () => {
			const o = await creerOrganisme(nouvelOrganisme);
			nouvelOrganisme = '';
			organismeChoisi = o.id;
		});
	}

	// --- Fiche organisme : onglets, logo ---
	let ongletOrg = $state('contacts');
	$effect(() => {
		void organismeChoisi;
		ongletOrg = 'contacts';
	});
	/** @type {HTMLInputElement | undefined} */
	let champLogo = $state();
	let logoUrl = $state('');
	$effect(() => {
		const chemin = organisme?.logo_chemin;
		logoUrl = '';
		if (!chemin) return;
		supabase.storage
			.from('fichiers')
			.createSignedUrl(chemin, 3600)
			.then(({ data }) => {
				if (organisme?.logo_chemin === chemin) logoUrl = data?.signedUrl ?? '';
			});
	});
	/** @param {Event} e */
	function deposerLogo(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const f = input.files?.[0];
		input.value = '';
		const o = organisme;
		if (!f || !o) return;
		agir(async () => {
			const chemin = `${o.espace_id}/${crypto.randomUUID()}/${f.name.replace(/[^\w.\-]+/g, '_')}`;
			const envoi = await supabase.storage.from('fichiers').upload(chemin, f, { contentType: f.type || undefined });
			if (envoi.error) throw envoi.error;
			await modifier('organismes', o.id, { logo_chemin: chemin });
		});
	}
	function contactDansOrganisme() {
		const nom = organisme?.nom ?? '';
		nouveauContact();
		saisie.organisme = nom;
	}

	function nouveauContact() {
		onglet = 'contacts';
		nouveau = true;
		choisi = null;
	}

	// Changement de contact : on referme le renommage et l'ajout de lien (sans suivre ces deux états)
	$effect(() => {
		organismeLibre = contact ? nomOrganisme(contact.organisme_id) : '';
		void contact?.id;
		untrack(() => {
			renommage.actif = false;
			lien.ouvert = false;
		});
	});
</script>

<div class="entete">
	<h1>Partenaires</h1>
	<button class="bouton" onclick={nouveauContact}>+ Nouveau contact</button>
</div>

<div class="onglets" role="tablist" aria-label="Partenaires">
	<button role="tab" aria-selected={onglet === 'contacts'} onclick={() => (onglet = 'contacts')}>Contacts</button>
	<button role="tab" aria-selected={onglet === 'organismes'} onclick={() => ((onglet = 'organismes'), (nouveau = false))}>Organismes</button>
</div>

{#if !fiches.disponible}
	<p class="message erreur">Partenaires : la base n'est pas encore à jour (migration 10 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if onglet === 'contacts'}
		<div class="deux-colonnes" class:fiche-ouverte={contact || nouveau}>
			<div class="liste-col">
				<label for="p-rech" class="visuellement-cache">Rechercher</label>
				<input id="p-rech" type="search" bind:value={recherche} placeholder="Nom, organisme, client" />
				<ul class="liste">
					{#each reseau as c (c.id)}
						<li>
							<button class:actif={c.id === choisi} onclick={() => ((choisi = c.id), (nouveau = false))}>
								<strong>{nomContact(c)}</strong>
								{#if sousTitre(c)}<span>{sousTitre(c)}</span>{/if}
							</button>
						</li>
					{:else}
						<li class="vide">Aucun contact.</li>
					{/each}
				</ul>
			</div>

			{#if nouveau}
				<section class="carte">
					<button class="lien retour" onclick={() => (nouveau = false)}>← Liste</button>
					<h2>Nouveau contact</h2>
					<form onsubmit={(e) => (e.preventDefault(), creer())}>
						<div class="deux">
							<div><label for="n-prenom">Prénom</label><input id="n-prenom" bind:value={saisie.prenom} /></div>
							<div><label for="n-nom">Nom</label><input id="n-nom" bind:value={saisie.nom} required /></div>
							<div><label for="n-tel">Téléphone</label><input id="n-tel" type="tel" bind:value={saisie.telephone} /></div>
							<div class="large"><label for="n-mail">E-mail</label><input id="n-mail" type="email" bind:value={saisie.email} /></div>
							<div><label for="n-org">Organisme</label><ChoixOrganisme id="n-org" bind:value={saisie.organisme} /></div>
							<div><label for="n-fonction">Fonction</label><input id="n-fonction" bind:value={saisie.fonction} /></div>
						</div>
						<fieldset>
							<legend>Clients liés</legend>
							{#if saisie.clients.length}
								<div class="pastilles">
									{#each saisie.clients as id (id)}
										<button type="button" class="pastille" onclick={() => (saisie.clients = saisie.clients.filter((x) => x !== id))}>{nomClient(id)} ×</button>
									{/each}
								</div>
							{/if}
							<label for="n-rech-cli" class="visuellement-cache">Rechercher un client</label>
							<input id="n-rech-cli" type="search" bind:value={rechercheClient} placeholder="Rechercher un client" />
							{#if rechercheClient.trim()}
								<div class="propositions">
									{#each clientsProposes.filter((c) => !saisie.clients.includes(c.id)).slice(0, 6) as cl (cl.id)}
										<button type="button" onclick={() => ((saisie.clients = [...saisie.clients, cl.id]), (rechercheClient = ''))}>{cl.nom}</button>
									{/each}
								</div>
							{/if}
						</fieldset>
						<div class="actions">
							<span class="espace"></span>
							<button type="button" class="bouton secondaire" onclick={() => (nouveau = false)}>Fermer</button>
							<button type="submit" class="bouton" disabled={!saisie.nom.trim() && !saisie.prenom.trim()}>Créer</button>
						</div>
					</form>
				</section>
			{:else if contact}
				<section class="carte">
					<button class="lien retour" onclick={() => (choisi = null)}>← Liste</button>
					{#if renommage.actif}
						<form class="renommage" onsubmit={(e) => (e.preventDefault(), renommer())}>
							<label for="r-prenom" class="visuellement-cache">Prénom</label>
							<input id="r-prenom" bind:value={renommage.prenom} placeholder="Prénom" />
							<label for="r-nom" class="visuellement-cache">Nom</label>
							<input id="r-nom" bind:value={renommage.nom} placeholder="Nom" />
							<button class="bouton" type="submit">OK</button>
							<button class="lien" type="button" onclick={() => (renommage.actif = false)}>Annuler</button>
						</form>
					{:else}
						<div class="titre">
							<h2>{nomContact(contact)}</h2>
							<button class="icone" aria-label="Renommer" title="Renommer" onclick={() => (renommage = { actif: true, prenom: contact.prenom ?? '', nom: contact.nom ?? '' })}>
								<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
							</button>
						</div>
					{/if}
					{#if sousTitre(contact)}<p class="sous">{sousTitre(contact)}</p>{/if}

					<ChampFiche champ={{ id: 'telephone', nom: 'Téléphone', type: 'telephone' }} valeur={contact.telephone} onsave={(v) => maj('telephone', v)} />
					<ChampFiche champ={{ id: 'email', nom: 'E-mail', type: 'email' }} valeur={contact.email} onsave={(v) => maj('email', v)} />
					<div class="trois">
						<div>
							<label for="c-org" class="lib">Organisme</label>
							<ChoixOrganisme id="c-org" bind:value={organismeLibre} onchoisir={changerOrganisme} />
						</div>
						<ChampFiche champ={{ id: 'fonction', nom: 'Fonction', type: 'texte' }} valeur={contact.fonction} onsave={(v) => maj('fonction', v)} />
					</div>

					<h3>Clients liés</h3>
					<div class="pastilles">
						{#each clientsDuContact(contact.id) as l (l.client_id)}
							<span class="lie">
								<a href="/clients/{l.client_id}">{libelleClient(l.client_id)}</a>{#if l.contexte}<em> · {l.contexte}</em>{/if}
								<button type="button" class="retirer" aria-label="Retirer {nomClient(l.client_id)}" onclick={() => agir(() => delierClient(contact.id, l.client_id))}>×</button>
							</span>
						{/each}
						{#if !lien.ouvert}
							<button type="button" class="pastille ajout" onclick={() => (lien.ouvert = true)}>+ Lier un client</button>
						{/if}
					</div>
					{#if lien.ouvert}
						<form class="lier" onsubmit={(e) => (e.preventDefault(), lier())}>
							<label for="l-cli" class="visuellement-cache">Client</label>
							<select id="l-cli" bind:value={lien.client}>
								<option value="">Client</option>
								{#each clientsActifs().filter((cl) => !clientsDuContact(contact.id).some((l) => l.client_id === cl.id)) as cl (cl.id)}
									<option value={cl.id}>{cl.nom}</option>
								{/each}
							</select>
							<label for="l-ctx" class="visuellement-cache">Contexte</label>
							<input id="l-ctx" bind:value={lien.contexte} placeholder="Contexte (audit bio, vendanges 2026…)" />
							<button class="bouton" type="submit" disabled={!lien.client}>Lier</button>
							<button class="lien" type="button" onclick={() => (lien.ouvert = false)}>Annuler</button>
						</form>
					{/if}

					<ChampFiche champ={{ id: 'note', nom: 'Note', type: 'texte_long' }} valeur={contact.note} onsave={(v) => maj('note', v)} />

					{#if historique.length}
						<h3 class="historique-titre">Historique</h3>
						<ul class="historique">
							{#each historique as h, i (i)}
								<li><span>{new Date(`${h.date}T00:00:00`).toLocaleDateString('fr-FR')}</span><span>{h.texte}</span></li>
							{/each}
						</ul>
					{/if}

					<div class="actions">
						<button class="lien danger" onclick={retirer}>Supprimer</button>
					</div>
				</section>
			{/if}
		</div>
	{:else}
		<div class="deux-colonnes" class:fiche-ouverte={!!organisme}>
			<div class="liste-col">
				<label for="o-rech" class="visuellement-cache">Rechercher</label>
				<input id="o-rech" type="search" bind:value={recherche} placeholder="Rechercher un organisme" />
				<form class="ajout-org" onsubmit={(e) => (e.preventDefault(), ajouterOrganisme())}>
					<label for="o-nouveau" class="visuellement-cache">Nouvel organisme</label>
					<input id="o-nouveau" bind:value={nouvelOrganisme} placeholder="Nouvel organisme" />
					<button class="bouton secondaire" type="submit" disabled={!nouvelOrganisme.trim()}>+</button>
				</form>
				<ul class="liste">
					{#each organismes as o (o.id)}
						<li>
							<button class:actif={o.id === organismeChoisi} onclick={() => (organismeChoisi = o.id)}>
								<strong>{o.nom}</strong>
								{#if o.type}<span>{o.type}</span>{/if}
							</button>
						</li>
					{:else}
						<li class="vide">Aucun organisme.</li>
					{/each}
				</ul>
			</div>
			{#if organisme}
				<section class="carte">
					<button class="lien retour" onclick={() => (organismeChoisi = null)}>← Liste</button>
					<div class="entete-org">
						<button type="button" class="logo" title={logoUrl ? 'Changer le logo' : 'Ajouter un logo'} aria-label={logoUrl ? 'Changer le logo' : 'Ajouter un logo'} onclick={() => champLogo?.click()}>
							{#if logoUrl}<img src={logoUrl} alt="" />{:else}<span>{organisme.nom.slice(0, 2).toUpperCase()}</span><small>+ Logo</small>{/if}
						</button>
						<input bind:this={champLogo} class="cache" type="file" accept="image/*" onchange={deposerLogo} />
						<div>
							<h2>{organisme.nom}</h2>
							{#if organisme.type}<p class="doux">{organisme.type}</p>{/if}
						</div>
					</div>
					<div class="onglets-org" role="tablist" aria-label="Organisme">
						<button role="tab" aria-selected={ongletOrg === 'contacts'} onclick={() => (ongletOrg = 'contacts')}>Contacts</button>
						<button role="tab" aria-selected={ongletOrg === 'coordonnees'} onclick={() => (ongletOrg = 'coordonnees')}>Coordonnées</button>
						<button role="tab" aria-selected={ongletOrg === 'suivi'} onclick={() => (ongletOrg = 'suivi')}>Suivi</button>
					</div>
					{#if ongletOrg === 'contacts'}
						<ul class="personnes">
							{#each fiches.contacts.filter((c) => c.organisme_id === organisme.id && !c.archived_at) as c (c.id)}
								<li>
									<button type="button" onclick={() => ((onglet = 'contacts'), (choisi = c.id))}>
										<strong>{nomContact(c)}</strong>
										{#if c.fonction}<span class="doux">{c.fonction}</span>{/if}
									</button>
								</li>
							{:else}
								<li class="vide">Aucun contact.</li>
							{/each}
						</ul>
						<button type="button" class="lien" onclick={contactDansOrganisme}>+ Contact</button>
					{:else if ongletOrg === 'coordonnees'}
						<div class="trois compact">
							<ChampFiche champ={{ id: 'o-nom', nom: 'Nom', type: 'texte' }} valeur={organisme.nom} onsave={(v) => majOrganisme('nom', v)} />
							<ChampFiche champ={{ id: 'o-type', nom: 'Type', type: 'texte' }} valeur={organisme.type} onsave={(v) => majOrganisme('type', v)} />
							<ChampFiche champ={{ id: 'o-tva', nom: 'N° TVA', type: 'texte' }} valeur={organisme.tva} onsave={(v) => majOrganisme('tva', v)} />
							<ChampFiche champ={{ id: 'o-tel', nom: 'Téléphone', type: 'telephone' }} valeur={organisme.telephone} onsave={(v) => majOrganisme('telephone', v)} />
							<ChampFiche champ={{ id: 'o-mail', nom: 'E-mail', type: 'email' }} valeur={organisme.email} onsave={(v) => majOrganisme('email', v)} />
							<div class="large"><ChampFiche champ={{ id: 'o-adr', nom: 'Adresse', type: 'adresse' }} valeur={organisme.adresse} onsave={(v) => majOrganisme('adresse', v)} /></div>
							<div class="large"><ChampFiche champ={{ id: 'o-note', nom: 'Note', type: 'texte_long' }} valeur={organisme.note} onsave={(v) => majOrganisme('note', v)} /></div>
						</div>
					{:else}
						<SuiviCabinet espaceId={espaces.actifId} organismeId={organisme.id} titre={false} />
					{/if}
				</section>
			{/if}
		</div>
	{/if}
{/if}

<style>
	.historique-titre {
		margin: 1rem 0 0.3rem;
		font-size: 1rem;
	}
	.historique {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.historique li {
		display: flex;
		gap: 1rem;
		padding: 0.55rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.historique li span:first-child {
		flex: none;
		width: 6rem;
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.entete {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 1rem;
	}
	h1 {
		margin: 0;
	}
	.onglets {
		display: flex;
		gap: 0.1rem;
		margin: 1rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.onglets button {
		font: inherit;
		background: none;
		border: 0;
		border-bottom: 3px solid transparent;
		margin-bottom: -1px;
		padding: 0.6rem 0.9rem;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.onglets button[aria-selected='true'] {
		color: var(--encre);
		font-weight: 600;
		border-bottom-color: var(--citron);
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
		background: #fff8f5;
	}
	.liste span,
	.vide,
	.sous {
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.sous {
		margin: -0.6rem 0 0;
		font-size: 1rem;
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
	.titre {
		display: flex;
		align-items: center;
		gap: 0.25rem;
	}
	h2 {
		margin: 0;
		font-size: 1.6rem;
	}
	h3 {
		margin: 0.3rem 0 0;
		font-size: 1rem;
	}
	.deux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0 1rem;
	}
	.entete-org {
		display: flex;
		align-items: center;
		gap: 1rem;
		margin: 0.5rem 0 1rem;
	}
	.entete-org h2 {
		margin: 0;
	}
	.doux {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.entete-org .doux {
		margin: 0.15rem 0 0;
	}
	.logo {
		flex: none;
		width: 4.2rem;
		height: 4.2rem;
		border-radius: var(--rayon);
		border: 1px dashed var(--bord);
		background: var(--accent-clair);
		color: var(--petrole);
		display: flex;
		flex-direction: column;
		align-items: center;
		justify-content: center;
		overflow: hidden;
		padding: 0;
		cursor: pointer;
		font: inherit;
		font-weight: 600;
	}
	.logo img {
		width: 100%;
		height: 100%;
		object-fit: contain;
		background: var(--carte);
	}
	.logo small {
		font-size: 0.65rem;
		font-weight: 500;
		color: var(--texte-doux);
	}
	.cache {
		display: none;
	}
	.onglets-org {
		display: inline-flex;
		align-self: flex-start;
		width: fit-content;
		flex-wrap: wrap;
		gap: 0.15rem;
		padding: 0.2rem;
		margin-bottom: 1rem;
		border: 1px solid var(--bord);
		border-radius: 999px;
	}
	.onglets-org button {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.9rem;
		border: 0;
		border-radius: 999px;
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.onglets-org button[aria-selected='true'] {
		background: var(--petrole);
		color: var(--carte);
		font-weight: 600;
	}
	.personnes {
		list-style: none;
		margin: 0 0 0.6rem;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
	}
	.personnes button {
		width: 100%;
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 0.25rem 0.6rem;
		text-align: left;
		font: inherit;
		padding: 0.5rem 0.75rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.personnes button:hover {
		border-color: var(--citron);
	}
	.trois.compact {
		gap: 0.5rem 1rem;
	}
	.trois {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 190px), 1fr));
		gap: 0.9rem 1rem;
	}
	.trois .lib {
		margin: 0 0 0.35rem;
	}
	.large {
		grid-column: 1 / -1;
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
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.45rem;
		align-items: center;
		margin-bottom: 0.4rem;
	}
	.pastille {
		font: inherit;
		font-size: 0.95rem;
		padding: 0.35rem 0.8rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--gris-bleute);
		color: var(--petrole);
		cursor: pointer;
	}
	.pastille.ajout {
		background: var(--carte);
		border-style: dashed;
	}
	.lie {
		display: inline-flex;
		align-items: center;
		gap: 0.2rem;
		padding: 0.35rem 0.4rem 0.35rem 0.8rem;
		border-radius: 999px;
		background: var(--gris-bleute);
	}
	.lie a {
		color: var(--petrole);
		text-decoration: none;
		font-weight: 500;
	}
	.lie em {
		color: var(--texte-doux);
	}
	.retirer {
		font: inherit;
		width: 1.6rem;
		height: 1.6rem;
		border: 0;
		border-radius: 999px;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.propositions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		margin-top: 0.5rem;
	}
	.propositions button {
		font: inherit;
		padding: 0.3rem 0.7rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.lier,
	.renommage,
	.ajout-org {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
	}
	.lier select,
	.lier input,
	.renommage input {
		flex: 1 1 10rem;
		width: auto;
	}
	.ajout-org {
		margin-top: 0.5rem;
		flex-wrap: nowrap;
	}
	.icone {
		width: 2.1rem;
		height: 2.1rem;
		display: grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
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
