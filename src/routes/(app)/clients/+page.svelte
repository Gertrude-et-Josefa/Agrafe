<script>
	import { taches, estFaite, enRetard } from '#lib/taches.svelte.js';
	import { supabase } from '#lib/supabase.js';
	import { espaces } from '#lib/espace.svelte.js';
	import { ref, chargerReferentiel, projetsDuClient, creerProjet, clientsActifs, archiver, supprimer, entreprisesDuClient, creerEntreprise } from '#lib/referentiel.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { goto } from '$app/navigation';

	/** @type {any | null} client en cours de modification ({} = nouveau) */
	let fiche = $state(null);
	/** @type {'fiche' | 'entreprises' | 'projets'} */
	let onglet = $state('fiche');
	let erreur = $state('');
	let occupe = $state(false);
	let nouveauProjet = $state('');
	let nouvelleEntreprise = $state({ nom: '', siret: '' });
	/** Entreprise ou projet en cours de modification @type {{ table: 'entreprises' | 'projets', id: string, nom: string, siret: string } | null} */
	let renommage = $state(null);
	let recherche = $state('');

	let voirArchives = $state(false);
	let archives = $derived(ref.clients.filter((c) => c.archived_at));
	let liste = $derived(
		clientsActifs().filter((c) =>
			`${c.nom} ${nomsEntreprises(c.id)}`.toLowerCase().includes(recherche.trim().toLowerCase())
		)
	);

	// Regroupement alphabétique
	const groupes = $derived.by(() => {
		/** @type {Map<string, any[]>} */
		const m = new Map();
		for (const c of [...liste].sort((a, b) => a.nom.localeCompare(b.nom, 'fr'))) {
			const l = (c.nom.normalize('NFD').replace(/\p{Diacritic}/gu, '').trim()[0] ?? '#').toUpperCase();
			const lettre = /[A-Z]/.test(l) ? l : '#';
			if (!m.has(lettre)) m.set(lettre, []);
			m.get(lettre)?.push(c);
		}
		return [...m].map(([lettre, clients]) => ({ lettre, clients }));
	});
	const initiales = (/** @type {string} */ nom) =>
		nom
			.split(/[\s-]+/)
			.filter((m) => /\p{L}/u.test(m[0] ?? ''))
			.slice(0, 2)
			.map((m) => m[0])
			.join('')
			.toUpperCase();
	/** Tâches ouvertes et en retard du client @param {string} clientId */
	function stats(clientId) {
		const ents = new Set(entreprisesDuClient(clientId).map((e) => e.id));
		const siennes = taches.liste.filter((t) => !estFaite(t) && (t.client_id === clientId || ents.has(t.entreprise_id)));
		return { ouvertes: siennes.filter((t) => !enRetard(t)).length, retard: siennes.filter((t) => enRetard(t)).length };
	}

	/** @param {string} clientId */
	const nomsEntreprises = (clientId) => entreprisesDuClient(clientId).map((e) => e.nom).join(', ');

	/** @param {any} c */
	function ouvrir(c) {
		// Un client existant s'ouvre sur sa fiche complète
		if (c) {
			goto(`/clients/${c.id}`);
			return;
		}
		erreur = '';
		nouveauProjet = '';
		onglet = 'fiche';
		fiche = c
			? { ...c, distance_ar_km: c.distance_ar_km ?? '', taux_horaire: c.taux_horaire ?? '' }
			: { nom: '', entreprise: '', adresse: '', distance_ar_km: '', taux_horaire: '', note: '' };
	}

	/** @param {SubmitEvent} e */
	async function enregistrer(e) {
		e.preventDefault();
		if (await sauver()) {
			const id = fiche.id;
			fiche = null;
			goto(`/clients/${id}`);
		}
	}

	/** Enregistre la fiche (sans fermer). @returns {Promise<boolean>} */
	async function sauver() {
		if (!fiche.nom?.trim()) {
			erreur = 'Le nom du client est obligatoire.';
			onglet = 'fiche';
			return false;
		}
		occupe = true;
		erreur = '';
		const nouveau = !fiche.id;
		const entreprise = nouveau ? fiche.entreprise?.trim() : '';
		const valeurs = {
			nom: fiche.nom.trim(),
			adresse: fiche.adresse?.trim() || null,
			distance_ar_km: fiche.distance_ar_km === '' ? null : Number(fiche.distance_ar_km),
			taux_horaire: fiche.taux_horaire === '' ? null : Number(fiche.taux_horaire),
			note: fiche.note?.trim() || null
		};
		const requete = fiche.id
			? supabase.from('clients').update(valeurs).eq('id', fiche.id).select().single()
			: supabase.from('clients').insert({ ...valeurs, espace_id: espaces.actifId }).select().single();
		const { data, error } = await requete;
		occupe = false;
		if (error) {
			erreur = messageErreur(error);
			return false;
		}
		// À la création, l'entreprise saisie devient la première entreprise du client
		if (entreprise) {
			try {
				await creerEntreprise(data.id, entreprise, { adresse: valeurs.adresse });
			} catch (e) {
				erreur = messageErreur(e);
			}
		}
		await chargerReferentiel(espaces.actifId);
		fiche = { ...data, distance_ar_km: data.distance_ar_km ?? '', taux_horaire: data.taux_horaire ?? '' };
		return true;
	}

	async function ajouterProjet() {
		if (!nouveauProjet.trim() || !fiche) return;
		// Nouveau client : on l'enregistre d'abord pour pouvoir lui rattacher le projet
		if (!fiche.id && !(await sauver())) return;
		try {
			await creerProjet(fiche.id, nouveauProjet);
			nouveauProjet = '';
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {any} c */
	function supprimerClient(c) {
		if (!confirm(`Supprimer « ${c.nom} » ? Il part dans la corbeille pendant 30 jours.`)) return;
		agir(async () => {
			await supprimer('clients', c.id);
			if (fiche?.id === c.id) fiche = null;
		});
	}

	/** Une entreprise par défaut (ou aucune) : proposée d'office sur les temps du client @param {string} id */
	function choisirDefaut(id) {
		const valeur = fiche.entreprise_defaut_id === id ? null : id;
		agir(async () => {
			const { error } = await supabase.from('clients').update({ entreprise_defaut_id: valeur }).eq('id', fiche.id);
			if (error) throw error;
			fiche.entreprise_defaut_id = valeur;
			const c = ref.clients.find((x) => x.id === fiche.id);
			if (c) c.entreprise_defaut_id = valeur;
		});
	}

	async function ajouterEntreprise() {
		if (!nouvelleEntreprise.nom.trim() || !fiche?.id) return;
		await agir(async () => {
			await creerEntreprise(fiche.id, nouvelleEntreprise.nom, { siret: nouvelleEntreprise.siret });
			fiche.entreprise_defaut_id = ref.clients.find((c) => c.id === fiche.id)?.entreprise_defaut_id ?? null;
			nouvelleEntreprise = { nom: '', siret: '' };
		});
	}

	/** @param {'entreprises' | 'projets'} table @param {any} x */
	function modifier(table, x) {
		renommage = { table, id: x.id, nom: x.nom, siret: x.siret ?? '' };
	}

	async function enregistrerRenommage() {
		const m = renommage;
		if (!m || !m.nom.trim()) return;
		await agir(async () => {
			/** @type {Record<string, any>} */
			const valeurs = { nom: m.nom.trim() };
			if (m.table === 'entreprises') valeurs.siret = m.siret.trim() || null;
			const { error } = await supabase.from(m.table).update(valeurs).eq('id', m.id);
			if (error) throw error;
			const x = /** @type {any[]} */ (ref[m.table]).find((y) => y.id === m.id);
			if (x) Object.assign(x, valeurs);
			renommage = null;
		});
	}

	/** @param {any} e */
	function supprimerEntreprise(e) {
		if (!confirm(`Supprimer l'entreprise « ${e.nom} » ? Elle part dans la corbeille pendant 30 jours.`)) return;
		agir(() => supprimer('entreprises', e.id));
	}

	/** @param {any} p */
	function supprimerProjet(p) {
		if (!confirm(`Supprimer le projet « #${p.nom} » ? Il part dans la corbeille pendant 30 jours.`)) return;
		agir(() => supprimer('projets', p.id));
	}

	let entreprisesArchivees = $derived(fiche?.id ? ref.entreprises.filter((e) => e.client_id === fiche.id && e.archived_at) : []);
	let projetsArchives = $derived(fiche?.id ? ref.projets.filter((p) => p.client_id === fiche.id && p.archived_at) : []);
</script>

<div class="entete">
	<h1>Clients</h1>
	<button class="bouton" onclick={() => ouvrir(null)}>+ Nouveau client</button>
</div>

{#if clientsActifs().length > 0}
	<label for="recherche" class="visuellement-cache">Rechercher un client</label>
	<input id="recherche" type="search" bind:value={recherche} placeholder="Rechercher un client" />
{/if}

{#if liste.length === 0 && !recherche}
	<p class="vide">Aucun client.</p>
{:else}
	{#each groupes as g (g.lettre)}
		<h2 class="lettre">{g.lettre}</h2>
		<ul class="cartes">
			{#each g.clients as c (c.id)}
				{@const st = stats(c.id)}
				<li class="carte-client">
					<a class="tete-client" href="/clients/{c.id}">
						<span class="avatar" aria-hidden="true">{initiales(c.nom)}</span>
						<span class="nom-client">{c.nom}</span>
					</a>
					{#if entreprisesDuClient(c.id).length}
						<div class="pastilles">
							{#each entreprisesDuClient(c.id) as e (e.id)}
								<a class="pastille-ent" class:principale={c.entreprise_defaut_id === e.id && entreprisesDuClient(c.id).length > 1} href="/clients/{c.id}?onglet={e.id}" title={c.entreprise_defaut_id === e.id ? 'Entreprise par défaut' : undefined}>
									{e.nom}
								</a>
							{/each}
						</div>
					{/if}
					{#if st.ouvertes || st.retard}
						<div class="indices">
							{#if st.ouvertes}<span>{st.ouvertes} {st.ouvertes > 1 ? 'tâches' : 'tâche'} à venir</span>{/if}
							{#if st.retard}<span class="retard">{st.retard} en retard</span>{/if}
						</div>
					{/if}
				</li>
			{/each}
		</ul>
	{/each}
{/if}

{#if archives.length}
	<button class="lien voir-archives" onclick={() => (voirArchives = !voirArchives)}>
		{voirArchives ? 'Masquer' : 'Voir'} les clients archivés ({archives.length})
	</button>
	{#if voirArchives}
		<ul class="liste archives">
			{#each archives as c (c.id)}
				<li class="ligne-archive">
					<span>{c.nom}</span>
					<button class="lien" onclick={() => agir(() => archiver('clients', c.id, false))}>Désarchiver</button>
					<button class="lien danger" onclick={() => supprimerClient(c)}>Supprimer</button>
				</li>
			{/each}
		</ul>
	{/if}
{/if}

{#if fiche}
	<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && (fiche = null)}>
		<div class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-client">
			<h2 id="titre-client">{fiche.id ? fiche.nom : 'Nouveau client'}</h2>
			{#if fiche}
				<div class="onglets" role="tablist" aria-label="Fiche client">
					<button type="button" role="tab" aria-selected={onglet === 'fiche'} onclick={() => (onglet = 'fiche')}>Fiche</button>
					{#if fiche.id}
						<button type="button" role="tab" aria-selected={onglet === 'entreprises'} onclick={() => (onglet = 'entreprises')}>
							Entreprises <span class="compte">{entreprisesDuClient(fiche.id).length}</span>
						</button>
					{/if}
					<button type="button" role="tab" aria-selected={onglet === 'projets'} onclick={() => (onglet = 'projets')}>
						Projets <span class="compte">{fiche.id ? projetsDuClient(fiche.id).length : 0}</span>
					</button>
				</div>
			{/if}
			{#if onglet === 'fiche'}
			<form onsubmit={enregistrer}>
				<label for="c-nom">Nom du client</label>
				<input id="c-nom" bind:value={fiche.nom} required />

				{#if !fiche.id}
					<label for="c-entreprise">Entreprise</label>
					<input id="c-entreprise" bind:value={fiche.entreprise} />
				{/if}

				<label for="c-adresse">Adresse</label>
				<input id="c-adresse" bind:value={fiche.adresse} />

				<div class="deux">
					<div>
						<label for="c-km">Distance aller-retour (km)</label>
						<input id="c-km" type="number" min="0" step="0.1" inputmode="decimal" bind:value={fiche.distance_ar_km} />
					</div>
					<div>
						<label for="c-taux">Taux horaire (€), si différent</label>
						<input id="c-taux" type="number" min="0" step="0.01" inputmode="decimal" bind:value={fiche.taux_horaire} />
					</div>
				</div>

				<label for="c-note">Note</label>
				<textarea id="c-note" rows="2" bind:value={fiche.note}></textarea>

				{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

				<div class="actions">
					{#if fiche.id}
						{#if fiche.archived_at}
							<button type="button" class="lien" onclick={() => agir(async () => { await archiver('clients', fiche.id, false); fiche.archived_at = null; })}>Désarchiver</button>
						{:else}
							<button type="button" class="lien" onclick={() => agir(async () => { await archiver('clients', fiche.id); fiche = null; })}>Archiver</button>
						{/if}
						<button type="button" class="lien danger" onclick={() => supprimerClient(fiche)}>Supprimer</button>
					{/if}
					<span class="espace"></span>
					<button type="button" class="bouton secondaire" onclick={() => (fiche = null)}>Fermer</button>
					<button type="submit" class="bouton" disabled={occupe}>Enregistrer</button>
				</div>
			</form>
			{:else if onglet === 'entreprises'}
				<ul class="projets">
					{#each entreprisesDuClient(fiche.id) as e (e.id)}
						{#if renommage && renommage.id === e.id}
							<li>
								<form class="ajout-projet ajout-entreprise renommage" onsubmit={(ev) => (ev.preventDefault(), enregistrerRenommage())}>
									<label for="r-nom" class="visuellement-cache">Nom de l'entreprise</label>
									<input id="r-nom" bind:value={renommage.nom} />
									<label for="r-siret" class="visuellement-cache">SIRET</label>
									<input id="r-siret" bind:value={renommage.siret} placeholder="SIRET" inputmode="numeric" />
									<button class="bouton" type="submit" disabled={!renommage.nom.trim()}>Enregistrer</button>
									<button class="lien" type="button" onclick={() => (renommage = null)}>Annuler</button>
								</form>
							</li>
						{:else}
						<li>
							<span>{e.nom}{#if e.siret} <span class="doux">· {e.siret}</span>{/if}</span>
							{#if entreprisesDuClient(fiche.id).length > 1}
								<button
									type="button"
									class="defaut"
									class:actif={fiche.entreprise_defaut_id === e.id}
									aria-pressed={fiche.entreprise_defaut_id === e.id}
									onclick={() => choisirDefaut(e.id)}
								>
									{fiche.entreprise_defaut_id === e.id ? '★ Par défaut' : '☆ Par défaut'}
								</button>
							{/if}
							<button class="lien" onclick={() => modifier('entreprises', e)}>Modifier</button>
							<button class="lien" onclick={() => agir(() => archiver('entreprises', e.id))}>Archiver</button>
						</li>
						{/if}
					{:else}
						<li class="vide">Aucune entreprise.</li>
					{/each}
				</ul>
				{#if entreprisesArchivees.length}
					<p class="sous-titre">Archivées</p>
					<ul class="projets">
						{#each entreprisesArchivees as e (e.id)}
							<li>
								<span class="doux">{e.nom}</span>
								<span>
									<button class="lien" onclick={() => agir(() => archiver('entreprises', e.id, false))}>Désarchiver</button>
									<button class="lien danger" onclick={() => supprimerEntreprise(e)}>Supprimer</button>
								</span>
							</li>
						{/each}
					</ul>
				{/if}
				<form class="ajout-projet ajout-entreprise" onsubmit={(ev) => (ev.preventDefault(), ajouterEntreprise())}>
					<label for="c-ent-nom" class="visuellement-cache">Nouvelle entreprise</label>
					<input id="c-ent-nom" bind:value={nouvelleEntreprise.nom} placeholder="Nom de l'entreprise" />
					<label for="c-ent-siret" class="visuellement-cache">SIRET</label>
					<input id="c-ent-siret" bind:value={nouvelleEntreprise.siret} placeholder="SIRET" inputmode="numeric" />
					<button class="bouton secondaire" type="submit" disabled={!nouvelleEntreprise.nom.trim()}>+ Ajouter</button>
				</form>
				<div class="actions">
					<span class="espace"></span>
					<button type="button" class="bouton secondaire" onclick={() => (fiche = null)}>Fermer</button>
				</div>
			{:else}
				<ul class="projets">
					{#each projetsDuClient(fiche.id) as p (p.id)}
						{#if renommage && renommage.id === p.id}
							<li>
								<form class="ajout-projet renommage" onsubmit={(ev) => (ev.preventDefault(), enregistrerRenommage())}>
									<label for="r-projet" class="visuellement-cache">Nom du projet</label>
									<input id="r-projet" bind:value={renommage.nom} />
									<button class="bouton" type="submit" disabled={!renommage.nom.trim()}>Enregistrer</button>
									<button class="lien" type="button" onclick={() => (renommage = null)}>Annuler</button>
								</form>
							</li>
						{:else}
							<li>
								<span>#{p.nom}</span>
								<span class="liens">
									<button class="lien" onclick={() => modifier('projets', p)}>Modifier</button>
									<button class="lien" onclick={() => agir(() => archiver('projets', p.id))}>Archiver</button>
								</span>
							</li>
						{/if}
					{:else}
						<li class="vide">Aucun projet.</li>
					{/each}
				</ul>
				{#if projetsArchives.length}
					<p class="sous-titre">Archivés</p>
					<ul class="projets">
						{#each projetsArchives as p (p.id)}
							<li>
								<span class="doux">#{p.nom}</span>
								<span>
									<button class="lien" onclick={() => agir(() => archiver('projets', p.id, false))}>Désarchiver</button>
									<button class="lien danger" onclick={() => supprimerProjet(p)}>Supprimer</button>
								</span>
							</li>
						{/each}
					</ul>
				{/if}
				<form class="ajout-projet" onsubmit={(e) => (e.preventDefault(), ajouterProjet())}>
					<label for="c-projet" class="visuellement-cache">Nouveau projet</label>
					<input id="c-projet" bind:value={nouveauProjet} placeholder="#nouveau projet" />
					<button class="bouton secondaire" type="submit" disabled={!nouveauProjet.trim()}>Ajouter</button>
				</form>
				<div class="actions">
					<span class="espace"></span>
					<button type="button" class="bouton secondaire" onclick={() => (fiche = null)}>Fermer</button>
				</div>
			{/if}
		</div>
	</div>
{/if}

<style>
	.liste .entreprises {
		flex-basis: 100%;
		order: 3;
		color: var(--texte-doux);
		font-size: 0.95rem;
		font-weight: 500;
	}
	.voir-archives {
		margin-top: 1rem;
		font-size: 0.9rem;
		color: var(--texte-doux);
	}
	.ligne-archive {
		display: flex;
		gap: 1rem;
		align-items: center;
		padding: 0.7rem 1rem;
		color: var(--texte-doux);
	}
	.ligne-archive span {
		margin-right: auto;
	}
	.danger {
		color: var(--erreur);
	}
	.sous-titre {
		margin: 1rem 0 0.25rem;
		font-size: 0.85rem;
		font-weight: 600;
		color: var(--texte-doux);
	}
	.doux {
		color: var(--texte-doux);
	}
	.onglets {
		display: flex;
		gap: 0.25rem;
		margin: 0.75rem 0 0.5rem;
		border-bottom: 1px solid var(--bord);
	}
	.onglets button {
		font: inherit;
		background: none;
		border: 0;
		border-bottom: 3px solid transparent;
		margin-bottom: -1px;
		padding: 0.5rem 0.8rem;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.onglets button[aria-selected='true'] {
		color: var(--encre);
		font-weight: 600;
		border-bottom-color: var(--citron);
	}
	.compte {
		font-size: 0.8rem;
		background: var(--gris-bleute);
		border-radius: 999px;
		padding: 0.05rem 0.45rem;
		margin-left: 0.2rem;
	}
	.entete {
		display: flex;
		justify-content: space-between;
		align-items: center;
		margin-bottom: 1rem;
	}
	h1 {
		margin: 0;
	}
	.lettre {
		margin: 1.25rem 0 0.5rem;
		font-size: 0.85rem;
		font-weight: 700;
		color: var(--texte-doux);
		letter-spacing: 0.05em;
	}
	.cartes {
		list-style: none;
		margin: 0;
		padding: 0;
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(min(100%, 280px), 1fr));
		gap: 0.75rem;
		align-items: start;
	}
	.carte-client {
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
		padding: 0.9rem 1rem;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		transition: border-color 0.15s;
	}
	.carte-client:hover {
		border-color: var(--citron);
	}
	.tete-client {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		color: var(--petrole);
		text-decoration: none;
		min-width: 0;
	}
	.avatar {
		flex: none;
		width: 2.6rem;
		height: 2.6rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		font-weight: 700;
		font-size: 0.9rem;
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.nom-client {
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.1rem;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
	}
	.pastille-ent {
		padding: 0.25rem 0.7rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		color: var(--petrole);
		font-size: 0.85rem;
		text-decoration: none;
		max-width: 100%;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
	}
	.pastille-ent:hover {
		background: var(--accent-clair);
	}
	.pastille-ent.principale {
		font-weight: 600;
		box-shadow: inset 0 0 0 1px var(--citron);
	}
	.indices {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		font-size: 0.82rem;
		color: var(--texte-doux);
	}
	.indices .retard {
		color: var(--erreur);
		font-weight: 600;
	}
	.liste {
		list-style: none;
		padding: 0;
		margin: 1rem 0 0;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
	}
	.liste li + li {
		border-top: 1px solid var(--bord);
	}
	.liste button {
		display: flex;
		gap: 0.15rem 0.75rem;
		flex-wrap: wrap;
		width: 100%;
		text-align: left;
		background: none;
		border: 0;
		padding: 0.8rem 1rem;
		font: inherit;
		color: inherit;
		cursor: pointer;
	}
	.liste button:hover {
		background: var(--fond);
	}
	.liste span,
	.vide {
		color: var(--texte-doux);
	}
	.droite {
		margin-left: auto;
	}
	.fond {
		position: fixed;
		inset: 0;
		background: rgb(0 0 0 / 0.4);
		display: grid;
		place-items: center;
		padding: 1rem;
		z-index: 20;
	}
	.fenetre {
		background: var(--carte);
		border-radius: var(--rayon);
		padding: 1.5rem;
		width: 100%;
		max-width: 560px;
		max-height: 90vh;
		overflow: auto;
	}
	h2 {
		margin: 0;
	}
	h3 {
		margin: 1.5rem 0 0.5rem;
	}
	.deux {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 0 1rem;
	}
	.actions {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		flex-wrap: wrap;
		margin-top: 1.25rem;
	}
	.espace {
		flex: 1;
	}
	/* Sur téléphone, les boutons passent à la ligne au lieu de sortir de la fenêtre */
	@media (max-width: 560px) {
		.actions .espace {
			flex-basis: 100%;
			height: 0;
		}
		.actions .bouton {
			flex: 1;
		}
	}
	.projets {
		list-style: none;
		padding: 0;
		margin: 0;
	}
	.projets li {
		display: flex;
		justify-content: space-between;
		padding: 0.35rem 0;
	}
	.ajout-entreprise input:nth-of-type(2) {
		max-width: 9rem;
	}
	.projets li {
		gap: 0.75rem;
		align-items: center;
	}
	.projets li > span:first-child {
		flex: 1;
		min-width: 0;
	}
	.liens {
		display: flex;
		gap: 0.75rem;
	}
	.renommage {
		width: 100%;
		margin: 0;
	}
	/* Sur téléphone : le nom prend toute la ligne, le reste dessous */
	@media (max-width: 560px) {
		.ajout-entreprise {
			flex-wrap: wrap;
		}
		.ajout-entreprise input:first-of-type {
			flex: 1 1 100%;
		}
		.ajout-entreprise input:nth-of-type(2) {
			flex: 1;
			max-width: none;
		}
	}
	.etoile {
		color: var(--petrole);
	}
	.defaut {
		font: inherit;
		font-size: 0.8rem;
		margin-left: auto;
		margin-right: 0.75rem;
		padding: 0.1rem 0.55rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.defaut.actif {
		background: var(--citron);
		border-color: var(--citron);
		color: var(--petrole);
		font-weight: 600;
	}
	.ajout-projet .bouton {
		white-space: nowrap;
	}
	.ajout-projet {
		display: flex;
		gap: 0.5rem;
		margin-top: 0.5rem;
	}
	.visuellement-cache {
		position: absolute;
		width: 1px;
		height: 1px;
		overflow: hidden;
		clip: rect(0 0 0 0);
	}
	@media (max-width: 480px) {
		.deux {
			grid-template-columns: 1fr;
		}
	}
</style>
