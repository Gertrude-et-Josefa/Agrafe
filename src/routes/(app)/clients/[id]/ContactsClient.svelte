<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { couleurClient, initiales } from '#lib/couleurs.js';
	import { messageErreur } from '#lib/erreurs.js';
	import {
		fiches,
		nomContact,
		entreprisesDuContact,
		reseauDuClient,
		nomOrganisme,
		creerContact,
		modifier,
		mettreALaCorbeille,
		lierEntreprise,
		delierEntreprise,
		emailsDe,
		enregistrerEmails,
		titulaireDuClient
	} from '#lib/fiches.svelte.js';
	import EmailsContact from '#lib/EmailsContact.svelte';

	/** @type {{ client: any, entreprises: any[] }} */
	let { client, entreprises } = $props();

	let erreur = $state('');
	/** @type {any | null} contact en cours de saisie ({} = nouveau) */
	let edition = $state(null);

	const ids = $derived(entreprises.map((e) => e.id));
	const directs = $derived(
		fiches.contacts.filter((c) => !c.archived_at && !c.reseau && entreprisesDuContact(c.id).some((x) => ids.includes(x)))
	);
	const reseau = $derived(reseauDuClient(client.id));
	let recherche = $state('');
	const sansAccent = (/** @type {string} */ t) => t.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
	const lignes = $derived.by(() => {
		const q = sansAccent(recherche.trim());
		const tit = titulaireDuClient(client.id);
		const propres = tit ? [tit, ...directs.filter((c) => c.id !== tit.id)] : directs;
		return [...propres.map((c) => ({ c, reseau: false })), ...reseau.map((c) => ({ c, reseau: true }))].filter(
			(l) =>
				!q ||
				sansAccent([nomContact(l.c), l.c.fonction, nomOrganisme(l.c.organisme_id), l.c.telephone, ...emailsDe(l.c).map((e) => `${e.email} ${e.libelle ?? ''}`)].filter(Boolean).join(' ')).includes(q)
		);
	});
	/** @param {string} contactId */
	const contexte = (contactId) => fiches.liensClients.find((x) => x.contact_id === contactId && x.client_id === client.id)?.contexte ?? '';
	let copie = $state('');
	/** @param {string} v */
	async function copierTexte(v) {
		try {
			await navigator.clipboard.writeText(v);
			copie = v;
			setTimeout(() => (copie = ''), 1200);
		} catch {
			// presse-papiers indisponible
		}
	}
	/** @param {string} contactId */
	const nomsEntreprises = (contactId) =>
		/** @type {string[]} */ (entreprisesDuContact(contactId)
			.map((x) => entreprises.find((e) => e.id === x)?.nom)
			.filter(Boolean));
	const estTitulaire = (/** @type {any} */ c) => titulaireDuClient(client.id)?.id === c.id;

	/** @param {any} c */
	function ouvrir(c) {
		erreur = '';
		edition = c
			? { ...c, liens: entreprisesDuContact(c.id).filter((x) => ids.includes(x)), emails: emailsDe(c).map((e) => ({ ...e })) }
			: { prenom: '', nom: '', fonction: '', telephone: '', note: '', emails: [], liens: entreprises.length === 1 ? [entreprises[0].id] : [] };
		if (!edition.emails.length) edition.emails = [{ email: '', libelle: '' }];
	}

	/** @param {string} x */
	function basculer(x) {
		edition.liens = edition.liens.includes(x) ? edition.liens.filter((/** @type {string} */ y) => y !== x) : [...edition.liens, x];
	}

	async function enregistrer() {
		if (!edition.nom?.trim() && !edition.prenom?.trim()) {
			erreur = 'Indiquez un prénom ou un nom.';
			return;
		}
		erreur = '';
		const valeurs = {
			prenom: edition.prenom?.trim() || null,
			nom: edition.nom?.trim() || null,
			fonction: edition.fonction?.trim() || null,
			telephone: edition.telephone?.trim() || null,
			note: edition.note?.trim() || null
		};
		try {
			if (edition.id) {
				await modifier('contacts', edition.id, valeurs);
				await enregistrerEmails(fiches.contacts.find((x) => x.id === edition.id) ?? edition, edition.emails);
				const avant = entreprisesDuContact(edition.id).filter((x) => ids.includes(x));
				for (const x of edition.liens) if (!avant.includes(x)) await lierEntreprise(edition.id, x);
				for (const x of avant) if (!edition.liens.includes(x)) await delierEntreprise(edition.id, x);
			} else {
				const nouveau = await creerContact(valeurs, edition.liens);
				await enregistrerEmails(nouveau, edition.emails);
			}
			edition = null;
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	async function retirer() {
		if (!edition?.id || !(await confirmer(`Supprimer « ${nomContact(edition)} » ? Il part dans la corbeille pendant 30 jours.`))) return;
		try {
			await mettreALaCorbeille('contacts', edition.id);
			edition = null;
		} catch (e) {
			erreur = messageErreur(e);
		}
	}
</script>

{#snippet copier(/** @type {string} */ v, /** @type {string} */ quoi)}
	<button type="button" class="copier" aria-label="Copier {quoi}" title={copie === v ? 'Copié' : 'Copier'} onclick={() => copierTexte(v)}>
		{#if copie === v}✓{:else}<svg viewBox="0 0 24 24" width="15" height="15" aria-hidden="true"><path d="M8 8h11v11H8zM5 16V5h11" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" /></svg>{/if}
	</button>
{/snippet}

{#if !fiches.disponible}
	<p class="message erreur">Contacts : la base n'est pas encore à jour (migration 10 à passer dans Supabase).</p>
{:else}
	{#if edition}
		<section class="carte">
			<h2>{edition.id ? nomContact(edition) : 'Nouveau contact'}</h2>
			<form onsubmit={(e) => (e.preventDefault(), enregistrer())}>
				<div class="deux">
					<div><label for="ct-prenom">Prénom</label><input id="ct-prenom" bind:value={edition.prenom} /></div>
					<div><label for="ct-nom">Nom</label><input id="ct-nom" bind:value={edition.nom} /></div>
					<div><label for="ct-fonction">Fonction</label><input id="ct-fonction" bind:value={edition.fonction} /></div>
					<div><label for="ct-tel">Téléphone</label><input id="ct-tel" type="tel" bind:value={edition.telephone} /></div>
				</div>
				<span class="etiquette">E-mails</span>
				<EmailsContact id="ct" bind:liste={edition.emails} />
				{#if entreprises.length}
					<fieldset>
						<legend>Entreprises</legend>
						{#each entreprises as e (e.id)}
							<label class="case"><input type="checkbox" checked={edition.liens.includes(e.id)} onchange={() => basculer(e.id)} />{e.nom}</label>
						{/each}
					</fieldset>
				{/if}
				<label for="ct-note">Note</label>
				<textarea id="ct-note" rows="2" bind:value={edition.note}></textarea>
				{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
				<div class="actions">
					{#if edition.id}<button type="button" class="lien danger" onclick={retirer}>Supprimer</button>{/if}
					<span class="espace"></span>
					<button type="button" class="bouton secondaire" onclick={() => (edition = null)}>Fermer</button>
					<button type="submit" class="bouton">Enregistrer</button>
				</div>
			</form>
		</section>
	{/if}

	<section class="liste">
		<div class="entete">
			<label for="rech-contact" class="visuellement-cache">Rechercher un contact</label>
			<input id="rech-contact" type="search" placeholder="Rechercher un contact" bind:value={recherche} />
			<button class="bouton secondaire" onclick={() => ouvrir(null)}>+ Ajouter un contact</button>
		</div>
		{#if lignes.length}
			<div class="defile">
				<table>
					<thead>
						<tr><th scope="col">Nom</th><th scope="col">Rôle</th><th scope="col">Entreprise ou organisme</th><th scope="col">Téléphone</th><th scope="col">E-mail</th></tr>
					</thead>
					<tbody>
						{#each lignes as l (l.c.id)}
							{@const c = l.c}
							<tr>
								<th scope="row">
									<span class="personne">
									<span class="avatar" style:background={couleurClient(c.id)} aria-hidden="true">{initiales(nomContact(c))}</span>
									<span>
									{#if l.reseau}
										<a class="nom" href="/partenaires?contact={c.id}">{nomContact(c)}</a> <span class="reseau">Réseau</span>
										{#if contexte(c.id)}<em class="contexte">{contexte(c.id)}</em>{/if}
									{:else}
										<button class="nom" onclick={() => ouvrir(c)}>{nomContact(c)}</button>
										{#if estTitulaire(c)}<span class="coord">Coordonnées</span>{/if}
									{/if}
									</span>
									</span>
								</th>
								<td>{#if c.fonction}<span class="role">{c.fonction}</span>{/if}</td>
								<td>
									<span class="pastilles">
										{#if l.reseau}
											{#if nomOrganisme(c.organisme_id)}<span class="organisme">{nomOrganisme(c.organisme_id)}</span>{/if}
										{:else}
											{#each nomsEntreprises(c.id) as n (n)}<span class="organisme" title={n}>{n}</span>{/each}
										{/if}
									</span>
								</td>
								<td class="nowrap">{#if c.telephone}<a href="tel:{c.telephone}">{c.telephone}</a> {@render copier(c.telephone, 'le téléphone')}{/if}</td>
								<td>
									<span class="mails">
										{#each emailsDe(c) as m (m.id ?? m.email)}
											<span class="nowrap"><a href="mailto:{m.email}">{m.email}</a>{#if m.libelle} <small class="libelle">{m.libelle}</small>{/if} {@render copier(m.email, "l'e-mail")}</span>
										{/each}
									</span>
								</td>
							</tr>
						{/each}
					</tbody>
				</table>
			</div>
		{:else if !edition}
			<p class="vide">Aucun contact.</p>
		{/if}
	</section>
{/if}

<style>
	.personne {
		display: inline-flex;
		align-items: center;
		gap: 0.6rem;
	}
	.avatar {
		flex: none;
		width: 2.1rem;
		height: 2.1rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		font-size: 0.78rem;
		font-weight: 700;
		color: var(--client-texte);
	}
	.role {
		display: inline-block;
		padding: 0.15rem 0.6rem;
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
		font-size: 0.85rem;
		font-weight: 600;
		white-space: nowrap;
	}
	.pastilles {
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: 0.25rem;
	}
	.organisme {
		display: inline-block;
		max-width: 14rem;
		padding: 0.1rem 0.55rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		color: var(--petrole);
		font-size: 0.8rem;
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.mails {
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
	}
	.libelle {
		margin-left: 0.35rem;
		color: var(--texte-doux);
		font-size: 0.78rem;
	}
	.etiquette {
		display: block;
		font-weight: 600;
		margin: 0.75rem 0 0.35rem;
	}
	tbody tr:hover {
		background: color-mix(in srgb, var(--accent-clair) 40%, transparent);
	}
	.liste {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	.entete {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		gap: 0.75rem;
		margin-bottom: 0.75rem;
	}
	.entete input {
		flex: 0 1 22rem;
		width: auto;
		min-width: 0;
	}
	.nowrap {
		white-space: nowrap;
	}
	td a {
		color: inherit;
		text-decoration: none;
	}
	.copier {
		display: inline-grid;
		place-items: center;
		width: 1.8rem;
		height: 1.8rem;
		vertical-align: middle;
		border: 0;
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.contexte {
		display: block;
		font-size: 0.82rem;
		font-weight: 400;
		color: var(--texte-doux);
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		margin-bottom: 1rem;
		max-width: 640px;
	}
	h2 {
		margin: 0;
		font-size: 1.05rem;
	}
	.deux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0 1rem;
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
	.case {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		font-weight: 400;
		margin: 0.3rem 0;
	}
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
		margin-top: 1rem;
	}
	.espace {
		flex: 1;
	}
	.danger {
		color: var(--erreur);
	}
	.defile {
		position: relative;
		overflow-x: auto;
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
		vertical-align: middle;
	}
	thead th {
		font-size: 0.8rem;
		color: var(--texte-doux);
		font-weight: 600;
	}
	.nom {
		font: inherit;
		font-weight: 600;
		background: none;
		border: 0;
		padding: 0;
		color: var(--petrole);
		cursor: pointer;
		text-align: left;
		text-decoration: none;
	}
	.coord {
		padding: 0.1rem 0.5rem;
		border-radius: 999px;
		background: var(--accent-clair);
		border: 1px solid var(--citron);
		color: var(--petrole);
		font-size: 0.75rem;
		font-weight: 600;
	}
	.reseau {
		padding: 0.1rem 0.5rem;
		border-radius: 999px;
		background: var(--erreur-fond);
		color: var(--erreur);
		font-size: 0.75rem;
		font-weight: 600;
	}
	.vide {
		color: var(--texte-doux);
	}
</style>
