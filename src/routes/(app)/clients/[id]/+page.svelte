<script>
	import { untrack } from 'svelte';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { page } from '$app/state';
	import { goto } from '$app/navigation';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import ChampFiche from '#lib/ChampFiche.svelte';
	import RechercheEntreprise from '#lib/RechercheEntreprise.svelte';
	import ContactsClient from './ContactsClient.svelte';
	import AccesClient from './AccesClient.svelte';
	import SitesRapides from './SitesRapides.svelte';
	import DouanesEntreprise from './DouanesEntreprise.svelte';
	import TempsClient from './TempsClient.svelte';
	import TachesEntreprise from './TachesEntreprise.svelte';
	import ArretPrestation from './ArretPrestation.svelte';
	import SuiviEntreprise from './SuiviEntreprise.svelte';
	import RelationsClient from './RelationsClient.svelte';
	import ProduitsEntreprise from './ProduitsEntreprise.svelte';
	import DestinatairesEntreprise from './DestinatairesEntreprise.svelte';
	import { espaceActif } from '#lib/espace.svelte.js';
	import {
		ref,
		entreprisesDuClient,
		projetsDuClient,
		creerEntreprise,
		creerProjet,
		archiver,
		supprimer
	} from '#lib/referentiel.svelte.js';
	import {
		fiches,
		typesDe,
		typeParDefaut,
		typeDeLEntreprise,
		rubriquesDe,
		champsDe,
		optionsDe,
		chargerValeurs,
		enregistrerValeur,
		contactsDeLEntreprise,
		nomContact,
		initiales,
		titulaireDuClient,
		emailsDe,
		enregistrerEmails,
		modifier as modifierFiche
	} from '#lib/fiches.svelte.js';
	import EmailsContact from '#lib/EmailsContact.svelte';

	const id = $derived(page.params.id ?? '');
	const client = $derived(ref.clients.find((c) => c.id === id) ?? null);
	const entreprises = $derived(client ? entreprisesDuClient(client.id) : []);

	/** onglet : 'coordonnees', 'contacts', 'temps', 'nouvelle' ou l'id d'une entreprise */
	let onglet = $state('coordonnees');
	/** note de relation mise en avant (arrivée depuis le Suivi) @type {string | null} */
	let noteRelation = $state(null);
	/** @param {string} n */
	function ouvrirRelation(n) {
		noteRelation = n;
		onglet = 'relations';
	}
	let erreur = $state('');
	/** @type {Record<string, Record<string, any>>} */
	let valeurs = $state({});
	let nouveauProjet = $state('');
	let ajoutProjet = $state(false);
	/** @type {{ nom: string, fiche: string, infos: any }} */
	let nouvelle = $state({ nom: '', fiche: '', infos: null });
	/** @type {string} */
	let sousOnglet = $state('informations');
	let arret = $state(false);
	// Sur téléphone, seules les premières informations sont dépliées
	const petitEcran = typeof window !== 'undefined' && window.matchMedia('(max-width: 700px)').matches;
	/** renommage du client depuis le titre */
	let renommage = $state('');
	/** nouvelle entreprise : annuaire d'abord, puis le formulaire (rempli ou manuel) */
	let saisieManuelle = $state(false);
	/** nom en cours de saisie sur une fiche entreprise : suggestions de l'annuaire */
	let nomSaisi = $state({ id: '', texte: '' });

	// Ouverture directe d'un onglet (?onglet=…)
	$effect(() => {
		const o = page.url.searchParams.get('onglet');
		if (o) onglet = o;
		const n = page.url.searchParams.get('note');
		if (n) noteRelation = n;
		const sous = page.url.searchParams.get('sous');
		if (sous) sousOnglet = sous;
	});

	// Valeurs des champs personnalisés du client et de ses entreprises
	$effect(() => {
		if (!client || !fiches.pret || !fiches.disponible) return;
		const cibles = [client.id, ...entreprises.map((e) => e.id)];
		chargerValeurs(cibles)
			.then((v) => (valeurs = v))
			.catch((e) => (erreur = messageErreur(e)));
	});

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	// --- Client : champs de base (colonnes de la table clients) ---
	const CHAMPS_CLIENT = [
		{ id: 'role', nom: 'Rôle', type: 'texte' },
		{ id: 'telephone', nom: 'Téléphone', type: 'telephone' },
		{ id: 'email', nom: 'E-mail', type: 'email' }
	];
	const CHAMPS_RELATION = [
		{ id: 'date_debut', nom: 'Début de la mission', type: 'date' },
		{ id: 'taux_horaire', nom: 'Taux horaire (€), si différent', type: 'nombre' }
	];

	// --- Coordonnées : la personne « titulaire » (un contact, migration 56) ---
	const titulaire = $derived(client ? titulaireDuClient(client.id) : null);
	/** @type {{ id?: string, email: string, libelle?: string | null }[]} */
	let emailsTitulaire = $state([]);
	// Recharge à l'arrivée sur une autre personne seulement (pas pendant la saisie)
	const titulaireId = $derived(titulaire?.id ?? null);
	$effect(() => {
		void titulaireId;
		untrack(() => {
			const t = titulaire;
			emailsTitulaire = t ? emailsDe(t).map((e) => ({ ...e })) : [];
			if (t && !emailsTitulaire.length) emailsTitulaire = [{ email: '', libelle: '' }];
		});
	});
	/** Champ du titulaire ; la fiche client suit (comme le fait la base) @param {string} colonne @param {any} v */
	function majTitulaire(colonne, v) {
		const t = titulaire;
		if (!t || !client) return;
		agir(async () => {
			const valeur = typeof v === 'string' ? v.trim() || null : v;
			const ancienNom = nomContact(t);
			if ((colonne === 'prenom' || colonne === 'nom') && !valeur && !(colonne === 'prenom' ? t.nom : t.prenom)) throw new Error('Indiquez un prénom ou un nom.');
			await modifierFiche('contacts', t.id, { [colonne]: valeur });
			if (colonne === 'fonction') client.role = valeur;
			if (colonne === 'telephone') client.telephone = valeur;
			if ((colonne === 'prenom' || colonne === 'nom') && client.nom.trim().toLowerCase() === ancienNom.trim().toLowerCase() && nomContact(t)) client.nom = nomContact(t);
		});
	}
	function majEmailsTitulaire() {
		const t = titulaire;
		if (!t || !client) return;
		agir(async () => {
			await enregistrerEmails(t, emailsTitulaire);
			client.email = t.email ?? null;
		});
	}

	/** @param {string} colonne @param {any} v */
	function majClient(colonne, v) {
		agir(async () => {
			const valeur = v === '' ? null : v;
			const { error } = await supabase.from('clients').update({ [colonne]: valeur }).eq('id', id);
			if (error) throw error;
			if (client) client[colonne] = valeur;
		});
	}

	/** @param {any} champ @param {string} cible @param {any} v */
	function majValeur(champ, cible, v) {
		agir(async () => {
			await enregistrerValeur(champ, cible, v);
			valeurs[cible] = { ...(valeurs[cible] ?? {}), [champ.id]: v === '' ? null : v };
		});
	}

	// --- Entreprise : un champ « clé » est rangé dans une colonne de l'entreprise ---
	/** @param {any} e @param {any} champ */
	const valeurEntreprise = (e, champ) => (champ.cle ? e[champ.cle] : valeurs[e.id]?.[champ.id]);
	/** Champ vide : on montre celui du client (téléphone, e-mail) @param {any} e @param {any} champ */
	const heriteDe = (e, champ) => (champ.cle === 'telephone' || champ.cle === 'email' ? client?.[champ.cle] || null : null);

	/** Bloc à coller dans une demande aux douanes : raison sociale, représentant, CVI, accise
	 * @param {any} e @param {any[]} rubriques */
	function blocDouanes(e, rubriques) {
		const champs = rubriques.flatMap((r) => champsDe(r.id));
		const val = (/** @type {RegExp} */ motif) => {
			const c = champs.find((x) => motif.test(x.nom));
			return c ? String(valeurEntreprise(e, c) ?? '').trim() : '';
		};
		return [
			`Raison sociale : ${e.nom}`,
			`Représentant : ${val(/^repr[ée]sentant/i) || client?.nom || ''}`,
			`CVI : ${val(/^cvi$/i)}`,
			`Accise : ${val(/accise/i)}`
		].join('\n');
	}
	let copieDouanes = $state(false);
	/** @param {any} e @param {any[]} rubriques */
	async function copierDouanes(e, rubriques) {
		try {
			await navigator.clipboard.writeText(blocDouanes(e, rubriques));
			copieDouanes = true;
			setTimeout(() => (copieDouanes = false), 1500);
		} catch {
			// presse-papiers refusé : rien à faire
		}
	}

	/** @param {any} e @param {any} champ @param {any} v */
	function majEntreprise(e, champ, v) {
		if (!champ.cle) return majValeur(champ, e.id, v);
		agir(async () => {
			const valeur = v === '' ? null : v;
			const { error } = await supabase.from('entreprises').update({ [champ.cle]: valeur }).eq('id', e.id);
			if (error) throw error;
			e[champ.cle] = valeur;
		});
	}

	/** @param {any} e @param {string} ficheId */
	function changerFicheType(e, ficheId) {
		agir(async () => {
			const { error } = await supabase.from('entreprises').update({ fiche_type_id: ficheId || null }).eq('id', e.id);
			if (error) throw error;
			e.fiche_type_id = ficheId || null;
			// Les valeurs reprises par la base dans la nouvelle fiche
			valeurs = await chargerValeurs([client.id, ...entreprises.map((x) => x.id)]);
		});
	}

	/** Les bulles des contacts vont sous la rubrique des coordonnées @param {any[]} rubriques */
	const rubriqueContacts = (rubriques) =>
		rubriques.find((r) => champsDe(r.id).some((c) => ['telephone', 'email', 'adresse'].includes(c.cle))) ?? rubriques[rubriques.length - 1];

	/**
	 * Remplit une entreprise avec les données de l'annuaire (SIRET, adresse, TVA, lien Pappers, statut).
	 * @param {any} e @param {any} infos @param {boolean} seulementVides
	 */
	async function appliquerAnnuaire(e, infos, seulementVides) {
		/** @type {Record<string, any>} */
		const colonnes = {};
		if (infos.siret && (!seulementVides || !e.siret)) colonnes.siret = infos.siret;
		if (infos.adresse && (!seulementVides || !e.adresse)) colonnes.adresse = infos.adresse;
		if (Object.keys(colonnes).length) {
			const { error } = await supabase.from('entreprises').update(colonnes).eq('id', e.id);
			if (error) throw error;
			Object.assign(e, colonnes);
		}
		const fiche = typeDeLEntreprise(e);
		if (!fiche) return;
		const champs = rubriquesDe(fiche.id).flatMap((r) => champsDe(r.id)).filter((c) => !c.cle);
		for (const [motif, valeur] of [[/tva/i, infos.tva], [/pappers/i, infos.pappers]]) {
			const c = champs.find((x) => /** @type {RegExp} */ (motif).test(x.nom));
			if (c && valeur && (!seulementVides || !valeurs[e.id]?.[c.id])) {
				await enregistrerValeur(c, e.id, valeur);
				valeurs[e.id] = { ...(valeurs[e.id] ?? {}), [c.id]: valeur };
			}
		}
		// Statut (forme juridique) : choix de la liste qui porte le même libellé
		const cs = champs.find((x) => x.type === 'liste' && /^statut$/i.test(x.nom.trim()));
		const option = cs && infos.statut ? optionsDe(cs.id).find((o) => o.libelle === infos.statut && !o.archived_at) : null;
		if (cs && option && (!seulementVides || !valeurs[e.id]?.[cs.id])) {
			await enregistrerValeur(cs, e.id, option.id);
			valeurs[e.id] = { ...(valeurs[e.id] ?? {}), [cs.id]: option.id };
		}
	}

	async function ajouterEntreprise() {
		if (!nouvelle.nom.trim() || !client) return;
		await agir(async () => {
			const e = await creerEntreprise(client.id, nouvelle.nom);
			if (nouvelle.fiche) {
				const { error } = await supabase.from('entreprises').update({ fiche_type_id: nouvelle.fiche }).eq('id', e.id);
				if (error) throw error;
				const x = ref.entreprises.find((y) => y.id === e.id);
				if (x) x.fiche_type_id = nouvelle.fiche;
			}
			const x = ref.entreprises.find((y) => y.id === e.id);
			if (nouvelle.infos && x) await appliquerAnnuaire(x, nouvelle.infos, false);
			nouvelle = { nom: '', fiche: '', infos: null };
			saisieManuelle = false;
			onglet = e.id;
		});
	}

	/** @param {string} entrepriseId */
	function choisirDefaut(entrepriseId) {
		if (!client) return;
		const valeur = client.entreprise_defaut_id === entrepriseId ? null : entrepriseId;
		agir(async () => {
			const { error } = await supabase.from('clients').update({ entreprise_defaut_id: valeur }).eq('id', client.id);
			if (error) throw error;
			client.entreprise_defaut_id = valeur;
		});
	}

	/** @param {any} e @param {string} [nom] */
	function renommer(e, nom) {
		const n = String(nom ?? '').trim();
		if (!n) return;
		agir(async () => {
			const { error } = await supabase.from('entreprises').update({ nom: n }).eq('id', e.id);
			if (error) throw error;
			e.nom = n;
		});
	}
	function renommerClient() {
		const n = renommage.trim();
		if (n) majClient('nom', n);
		renommage = '';
	}

	/** @param {any} e */
	async function supprimerEntreprise(e) {
		if (!(await confirmer(`Supprimer l'entreprise « ${e.nom} » ? Elle part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			await supprimer('entreprises', e.id);
			onglet = 'coordonnees';
		});
	}

	async function supprimerClient() {
		if (!client || !(await confirmer(`Supprimer « ${client.nom} » ? Il part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			await supprimer('clients', client.id);
			goto('/clients');
		});
	}

	async function ajouterLeProjet() {
		if (!nouveauProjet.trim() || !client) return;
		await agir(async () => {
			await creerProjet(client.id, nouveauProjet);
			nouveauProjet = '';
			ajoutProjet = false;
		});
	}

	const entrepriseActive = $derived(entreprises.find((e) => e.id === onglet) ?? null);
</script>

{#if client && arret}
	<ArretPrestation {client} onfermer={() => (arret = false)} />
{/if}
{#if !client}
	<p class="vide">{ref.espaceId ? 'Client introuvable.' : ''}</p>
	<a href="/clients">← Clients</a>
{:else}
	<header class="entete">
		<div>
			<a href="/clients" class="retour">← Clients</a>
			{#if renommage}
				<form class="renommage titre-client" onsubmit={(ev) => (ev.preventDefault(), renommerClient())}>
					<label for="ren-client" class="visuellement-cache">Nom du client</label>
					<!-- svelte-ignore a11y_autofocus -->
					<input id="ren-client" bind:value={renommage} autofocus />
					<button class="bouton" type="submit">OK</button>
					<button class="lien" type="button" onclick={() => (renommage = '')}>Annuler</button>
				</form>
			{:else}
				<div class="titre-client">
					<h1>{client.nom}</h1>
					<button class="icone" aria-label="Renommer le client" title="Renommer" onclick={() => (renommage = client?.nom ?? '')}>
						<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
					</button>
				</div>
			{/if}
			{#if entreprises.length}<p class="sous">{entreprises.map((e) => e.nom).join(' · ')}</p>{/if}
		</div>
		<div class="projets" aria-label="Projets">
			{#each projetsDuClient(client.id) as p (p.id)}<span class="projet">#{p.nom}</span>{/each}
			{#if ajoutProjet}
				<form onsubmit={(e) => (e.preventDefault(), ajouterLeProjet())}>
					<label for="nv-projet" class="visuellement-cache">Nouveau projet</label>
					<!-- svelte-ignore a11y_autofocus -->
					<input id="nv-projet" bind:value={nouveauProjet} placeholder="#projet" autofocus onblur={() => !nouveauProjet && (ajoutProjet = false)} />
				</form>
			{:else}
				<button type="button" class="plus" aria-label="Nouveau projet" title="Nouveau projet" onclick={() => (ajoutProjet = true)}>+</button>
			{/if}
		</div>
	</header>

	<div class="onglets" role="tablist" aria-label="Fiche client">
		<button role="tab" aria-selected={onglet === 'coordonnees'} onclick={() => (onglet = 'coordonnees')}>Coordonnées</button>
		<button role="tab" aria-selected={onglet === 'relations'} onclick={() => ((noteRelation = null), (onglet = 'relations'))}>Relations</button>
		{#each entreprises as e (e.id)}
			<button role="tab" aria-selected={onglet === e.id} onclick={() => (onglet = e.id)}>{e.nom}</button>
		{/each}
		<button role="tab" aria-selected={onglet === 'contacts'} onclick={() => (onglet = 'contacts')}>Contacts</button>
		<button role="tab" aria-selected={onglet === 'liens'} onclick={() => (onglet = 'liens')}>Liens</button>
		<button role="tab" aria-selected={onglet === 'temps'} onclick={() => (onglet = 'temps')}>Temps</button>
	</div>

	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if onglet === 'coordonnees'}
		<div class="grille">
			<section class="carte">
				<h2>Coordonnées</h2>
				{#if titulaire}
					<div class="deux">
						<ChampFiche champ={{ id: 'prenom', nom: 'Prénom', type: 'texte' }} valeur={titulaire.prenom} onsave={(v) => majTitulaire('prenom', v)} />
						<ChampFiche champ={{ id: 'nom', nom: 'Nom', type: 'texte' }} valeur={titulaire.nom} onsave={(v) => majTitulaire('nom', v)} />
					</div>
					<ChampFiche champ={{ id: 'fonction', nom: 'Rôle', type: 'texte' }} valeur={titulaire.fonction} onsave={(v) => majTitulaire('fonction', v)} />
					<ChampFiche champ={{ id: 'telephone', nom: 'Téléphone', type: 'telephone' }} valeur={titulaire.telephone} onsave={(v) => majTitulaire('telephone', v)} />
					<span class="etiquette-emails">E-mails</span>
					<EmailsContact id="coord" bind:liste={emailsTitulaire} onchange={majEmailsTitulaire} />
				{:else}
					<ChampFiche champ={{ id: 'nom', nom: 'Nom', type: 'texte' }} valeur={client.nom} onsave={(v) => v && majClient('nom', v)} />
					{#each CHAMPS_CLIENT as c (c.id)}
						<ChampFiche champ={c} valeur={client[c.id]} onsave={(v) => majClient(c.id, v)} />
					{/each}
				{/if}
				{#if fiches.disponible}
					{#each rubriquesDe(typeParDefaut('client')?.id ?? '') as r (r.id)}
						{#if champsDe(r.id).length}
							<h3>{r.nom}</h3>
							<div class="deux">
								{#each champsDe(r.id) as c (c.id)}
									<ChampFiche champ={c} valeur={valeurs[client.id]?.[c.id]} onsave={(v) => majValeur(c, client.id, v)} />
								{/each}
							</div>
						{/if}
					{/each}
				{/if}
			</section>

			<div class="colonne">
			<section class="carte">
				<h2>Entreprises</h2>
				<ul class="entreprises">
					{#each entreprises as e (e.id)}
						<li>
							<button type="button" class="nom" onclick={() => (onglet = e.id)}>
								<strong>{e.nom}</strong>
								{#if fiches.disponible}<span class="doux">fiche {typeDeLEntreprise(e)?.nom ?? ''}</span>{/if}
							</button>
							{#if entreprises.length > 1}
								<button type="button" class="etoile" class:actif={client.entreprise_defaut_id === e.id} aria-pressed={client.entreprise_defaut_id === e.id} onclick={() => choisirDefaut(e.id)} title="Entreprise par défaut sur les temps">
									{client.entreprise_defaut_id === e.id ? '★' : '☆'} Par défaut
								</button>
							{/if}
						</li>
					{:else}
						<li class="doux">Aucune entreprise.</li>
					{/each}
				</ul>
				<button type="button" class="bouton secondaire" onclick={() => ((onglet = 'nouvelle'), (saisieManuelle = false), (nouvelle = { nom: '', fiche: '', infos: null }))}>+ Nouvelle entreprise</button>
			</section>

			</div>
		</div>

		<div class="actions-bas">
			{#if !client.archived_at}
				<button class="bouton secondaire arret" onclick={() => (arret = true)}>Arrêter la prestation</button>
			{/if}
			{#if client.archived_at}
				<button class="lien" onclick={() => agir(async () => { await archiver('clients', client.id, false); })}>Désarchiver</button>
			{:else}
				<button class="lien" onclick={() => agir(async () => { await archiver('clients', client.id); goto('/clients'); })}>Archiver</button>
			{/if}
			<button class="lien danger" onclick={supprimerClient}>Supprimer</button>
		</div>
	{:else if onglet === 'relations'}
		<RelationsClient {client} champs={CHAMPS_RELATION} onmaj={majClient} noteOuverte={noteRelation} />
	{:else if onglet === 'nouvelle'}
		<section class="carte etroite">
			<h2>Nouvelle entreprise</h2>
			{#if !saisieManuelle && !nouvelle.infos}
				<RechercheEntreprise focus onchoix={(infos) => ((nouvelle.nom = infos.nom), (nouvelle.infos = infos))} />
				<button type="button" class="lien manuel" onclick={() => (saisieManuelle = true)}>Renseigner manuellement</button>
			{:else}
			<form onsubmit={(e) => (e.preventDefault(), ajouterEntreprise())}>
				<label for="ne-nom">Nom</label>
				<!-- svelte-ignore a11y_autofocus -->
				<input id="ne-nom" bind:value={nouvelle.nom} autofocus />
				{#if fiches.disponible && typesDe('entreprise').length > 1}
					<label for="ne-fiche">Fiche type</label>
					<select id="ne-fiche" bind:value={nouvelle.fiche}>
						<option value="">{typeParDefaut('entreprise')?.nom ?? ''}</option>
						{#each typesDe('entreprise').filter((f) => !f.par_defaut) as f (f.id)}<option value={f.id}>{f.nom}</option>{/each}
					</select>
				{/if}
				<div class="actions-bas">
					<button type="button" class="lien" onclick={() => ((saisieManuelle = false), (nouvelle = { nom: '', fiche: '', infos: null }))}>Retour à l'annuaire</button>
					<button class="bouton" type="submit" disabled={!nouvelle.nom.trim()}>Créer</button>
				</div>
			</form>
			{/if}
		</section>
	{:else if entrepriseActive}
		{@const e = entrepriseActive}
		{@const fiche = typeDeLEntreprise(e)}
		{@const rubriques = fiche ? rubriquesDe(fiche.id) : []}
		<div class="barre-entreprise">
		<div class="sous-onglets" role="tablist" aria-label="Entreprise">
			<button role="tab" aria-selected={sousOnglet === 'informations'} onclick={() => (sousOnglet = 'informations')}>Informations</button>
			<button role="tab" aria-selected={sousOnglet === 'suivi'} onclick={() => (sousOnglet = 'suivi')}>Suivi</button>
			<button role="tab" aria-selected={sousOnglet === 'taches'} onclick={() => (sousOnglet = 'taches')}>Tâches</button>
			{#if espaceActif()?.pack === 'viticole'}
				<button role="tab" aria-selected={sousOnglet === 'cuvees'} onclick={() => (sousOnglet = 'cuvees')}>Produits</button>
				<button role="tab" aria-selected={sousOnglet === 'destinataires'} onclick={() => (sousOnglet = 'destinataires')}>Destinataires</button>
				<button role="tab" aria-selected={sousOnglet === 'douanes'} onclick={() => (sousOnglet = 'douanes')}>Douanes</button>
			{/if}
		</div>
		{#if client}<SitesRapides {client} entreprise={e} />{/if}
		</div>
		{#if sousOnglet === 'taches'}
			{#key e.id}<TachesEntreprise entreprise={e} />{/key}
		{:else if sousOnglet === 'cuvees' && espaceActif()?.pack === 'viticole'}
			{#key e.id}<ProduitsEntreprise entreprise={e} />{/key}
		{:else if sousOnglet === 'douanes' && espaceActif()?.pack === 'viticole'}
			{@const champAccise = rubriques.flatMap((r) => champsDe(r.id)).find((c) => /accise/i.test(c.nom)) ?? null}
			<DouanesEntreprise entreprise={e} {champAccise} valeurAccise={champAccise ? valeurEntreprise(e, champAccise) : null} onsaveAccise={(v) => champAccise && majEntreprise(e, champAccise, v)} />
		{:else if sousOnglet === 'destinataires' && espaceActif()?.pack === 'viticole'}
			{#key e.id}<DestinatairesEntreprise entreprise={e} />{/key}
		{:else if sousOnglet === 'suivi'}
			{#key e.id}<SuiviEntreprise entrepriseId={e.id} onrelation={ouvrirRelation} />{/key}
		{:else}
		<div class="barre">
			<span class="espace"></span>
			{#if fiches.disponible && typesDe('entreprise').length > 1}
				<label for="ft" class="inline">Fiche type</label>
				<select id="ft" class="court" value={e.fiche_type_id ?? ''} onchange={(ev) => changerFicheType(e, /** @type {HTMLSelectElement} */ (ev.currentTarget).value)}>
					<option value="">{typeParDefaut('entreprise')?.nom} (par défaut)</option>
					{#each typesDe('entreprise').filter((f) => !f.par_defaut) as f (f.id)}<option value={f.id}>{f.nom}</option>{/each}
				</select>
			{/if}
		</div>

		{#if !fiches.disponible}
			<p class="message erreur">Fiches : la base n'est pas encore à jour (migration 10 à passer dans Supabase).</p>
		{:else}
			<div class="grille">
				{#each rubriques as r, i (r.id)}
					<details class="carte rubrique" open={!petitEcran || i === 0}>
						<summary>
							<h2>{r.nom}</h2>
							{#if champsDe(r.id).some((c) => /^cvi$/i.test(c.nom))}
								<button type="button" class="icone copier-bloc" aria-label={copieDouanes ? 'Copié' : 'Copier pour les douanes'} title={copieDouanes ? 'Copié' : 'Copier pour les douanes'} onclick={(ev) => (ev.preventDefault(), copierDouanes(e, rubriques))}>
									{#if copieDouanes}
										<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M5 12l5 5 9-10" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" /></svg>
									{:else}
										<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2" fill="none" stroke="currentColor" stroke-width="1.8" /><path d="M5 15V6a2 2 0 0 1 2-2h9" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" /></svg>
									{/if}
								</button>
							{/if}
						</summary>
						<div class="deux">
							{#if i === 0}
								<div class="large">
									<ChampFiche champ={{ id: `nom-${e.id}`, nom: 'Nom', type: 'texte' }} valeur={e.nom} onsave={(v) => renommer(e, String(v ?? ''))} onsaisie={(t) => (nomSaisi = { id: e.id, texte: t })} />
									{#if nomSaisi.id === e.id && nomSaisi.texte.trim().length >= 3}
										<RechercheEntreprise
											requete={nomSaisi.texte}
											onchoix={(infos) =>
												agir(async () => {
													nomSaisi = { id: '', texte: '' };
													if (infos.nom) renommer(e, infos.nom);
													await appliquerAnnuaire(e, infos, true);
												})}
										/>
									{/if}
								</div>
							{/if}
							{#each champsDe(r.id) as c (c.id)}
								<div class:large={c.type === 'texte_long' || c.type === 'adresse' || c.type === 'choix_multiples' || c.type === 'email'}>
									<ChampFiche champ={c} valeur={valeurEntreprise(e, c)} herite={heriteDe(e, c)} onsave={(v) => majEntreprise(e, c, v)} />
								</div>
							{/each}
						</div>
						{#if r.id === rubriqueContacts(rubriques)?.id && contactsDeLEntreprise(e.id).length}
							<div class="bulles-bloc">
								<span class="libelle">Contacts</span>
								<div class="bulles">
									{#each contactsDeLEntreprise(e.id) as ct (ct.id)}
										<button type="button" class="bulle" onclick={() => (onglet = 'contacts')}>
											<span class="initiales" aria-hidden="true">{initiales(ct)}</span>{nomContact(ct)}
										</button>
									{/each}
								</div>
							</div>
						{/if}
					</details>
				{/each}
			</div>
		{/if}

		<div class="actions-bas">
			{#if entreprises.length > 1}
				<button class="lien" onclick={() => choisirDefaut(e.id)}>{client.entreprise_defaut_id === e.id ? '★ Par défaut' : '☆ Mettre par défaut'}</button>
			{/if}
			<button class="lien" onclick={() => agir(async () => { await archiver('entreprises', e.id); onglet = 'coordonnees'; })}>Archiver</button>
			<button class="lien danger" onclick={() => supprimerEntreprise(e)}>Supprimer</button>
		</div>
		{/if}
	{:else if onglet === 'contacts'}
		<ContactsClient {client} {entreprises} />
	{:else if onglet === 'liens'}
		<AccesClient {client} {entreprises} />
	{:else if onglet === 'temps'}
		<TempsClient {client} {entreprises} />
	{:else}
		<p class="vide">Cette entreprise n'existe plus.</p>
	{/if}
{/if}

<style>
	.rubrique > summary {
		list-style: none;
		cursor: pointer;
	}
	.rubrique > summary::-webkit-details-marker {
		display: none;
	}
	.rubrique > summary h2 {
		display: inline;
	}
	@media (max-width: 700px) {
		.rubrique > summary::before {
			content: '▸ ';
		}
		.rubrique[open] > summary::before {
			content: '▾ ';
		}
	}
	.entete {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: flex-end;
		gap: 0.75rem;
	}
	.retour {
		font-size: 0.9rem;
		color: var(--texte-doux);
		text-decoration: none;
	}
	h1 {
		margin: 0.2rem 0 0;
	}
	.sous {
		margin: 0.15rem 0 0;
		color: var(--texte-doux);
	}
	.projets {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
		align-items: center;
	}
	.projet {
		padding: 0.15rem 0.6rem;
		border-radius: 999px;
		background: #ffe4d9;
		color: #8a2a10;
		font-size: 0.85rem;
	}
	.projets input {
		width: 9rem;
		padding: 0.25rem 0.6rem;
		font-size: 0.9rem;
	}
	.plus {
		font: inherit;
		width: 1.8rem;
		height: 1.8rem;
		border-radius: 999px;
		border: 1px dashed var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.onglets {
		display: flex;
		gap: 0.1rem;
		margin: 1rem 0;
		border-bottom: 1px solid var(--bord);
		overflow-x: auto;
		scrollbar-width: none;
	}
	.onglets button {
		flex: none;
		font: inherit;
		background: none;
		border: 0;
		border-bottom: 3px solid transparent;
		margin-bottom: -1px;
		padding: 0.6rem 0.9rem;
		color: var(--texte-doux);
		cursor: pointer;
		white-space: nowrap;
	}
	.onglets button[aria-selected='true'] {
		color: var(--encre);
		font-weight: 600;
		border-bottom-color: var(--citron);
	}
	.grille {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 360px), 1fr));
		gap: 1rem;
		align-items: start;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 0.9rem;
		min-width: 0;
	}
	.etiquette-emails {
		display: block;
		font-weight: 600;
		margin: 0.5rem 0 0.35rem;
	}
	.barre-entreprise {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		justify-content: space-between;
		gap: 0.6rem 1rem;
		margin-bottom: 1rem;
	}
	.sous-onglets {
		display: inline-flex;
		flex-wrap: wrap;
		gap: 0.15rem;
		max-width: 100%;
		padding: 0.2rem;
		border: 1px solid var(--bord);
		border-radius: 999px;
		background: var(--carte);
	}
	.sous-onglets button {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.9rem;
		border: 0;
		border-radius: 999px;
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
		transition:
			background 0.15s,
			color 0.15s;
	}
	.sous-onglets button:hover {
		color: var(--petrole);
		background: var(--accent-clair);
	}
	.sous-onglets button[aria-selected='true'] {
		background: var(--petrole);
		color: var(--carte);
		font-weight: 600;
	}
	.arret {
		border-color: var(--corail);
		color: var(--petrole);
	}
	.colonne {
		display: flex;
		flex-direction: column;
		gap: 1rem;
		min-width: 0;
	}
	.carte.etroite {
		max-width: 520px;
	}
	h2 {
		margin: 0;
		font-size: 1.05rem;
	}
	h3 {
		margin: 0.4rem 0 0;
		font-size: 0.95rem;
	}
	.deux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 200px), 1fr));
		gap: 0.9rem;
	}
	.large {
		grid-column: 1 / -1;
	}
	.entreprises {
		list-style: none;
		padding: 0;
		margin: 0;
		display: flex;
		flex-direction: column;
		gap: 0.5rem;
	}
	.entreprises li {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		padding: 0.25rem 0.5rem 0.25rem 0.25rem;
	}
	.entreprises .nom {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-wrap: wrap;
		gap: 0 0.5rem;
		align-items: baseline;
		text-align: left;
		font: inherit;
		background: none;
		border: 0;
		padding: 0.5rem;
		color: var(--petrole);
		cursor: pointer;
	}
	.doux {
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.etoile {
		font: inherit;
		font-size: 0.85rem;
		padding: 0.15rem 0.6rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
		white-space: nowrap;
	}
	.etoile.actif {
		background: var(--citron);
		border-color: var(--citron);
		color: var(--petrole);
		font-weight: 600;
	}
	.carte > .bouton {
		align-self: flex-start;
	}
	.actions-bas {
		display: flex;
		flex-wrap: wrap;
		gap: 1.25rem;
		align-items: center;
		margin-top: 1.25rem;
	}
	.danger {
		color: var(--erreur);
	}
	.barre {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.6rem;
		margin-bottom: 1rem;
	}
	.espace {
		flex: 1;
	}
	.inline {
		margin: 0;
		font-size: 0.9rem;
		color: var(--texte-doux);
		font-weight: 500;
	}
	.court {
		width: auto;
		min-width: 0;
		max-width: 100%;
	}
	.icone {
		width: 2.1rem;
		height: 2.1rem;
		display: grid;
		place-items: center;
		flex: none;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.icone:hover {
		background: var(--gris-bleute);
		color: var(--petrole);
	}
	.titre-client {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}
	.rubrique > summary {
		position: relative;
	}
	.copier-bloc {
		position: absolute;
		top: 50%;
		right: 0;
		transform: translateY(-50%);
		width: 2.4rem;
		height: 2.4rem;
		border: 1px solid var(--citron);
		border-radius: var(--rayon-champ);
		background: var(--accent-clair);
		color: var(--petrole);
		transition: background 0.15s, transform 0.15s;
	}
	.copier-bloc:hover,
	.copier-bloc:focus-visible {
		background: var(--citron);
		color: var(--petrole);
		transform: translateY(-50%) scale(1.06);
	}
	.copier-bloc[aria-label='Copié'] {
		background: var(--citron);
	}
	.manuel {
		margin-top: 0.75rem;
	}
	.renommage {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		align-items: center;
	}
	.renommage input {
		width: auto;
		flex: 1 1 14rem;
	}
	.libelle {
		display: block;
		font-weight: 600;
		font-size: 0.9rem;
		margin-bottom: 0.4rem;
	}
	.bulles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
	.bulle {
		display: inline-flex;
		align-items: center;
		gap: 0.5rem;
		font: inherit;
		font-weight: 500;
		padding: 0.3rem 0.8rem 0.3rem 0.3rem;
		border-radius: 999px;
		border: 0;
		background: var(--accent-clair);
		color: var(--petrole);
		cursor: pointer;
	}
	.initiales {
		width: 1.6rem;
		height: 1.6rem;
		border-radius: 999px;
		background: var(--corail);
		display: grid;
		place-items: center;
		font-size: 0.75rem;
		font-weight: 700;
	}
	.vide {
		color: var(--texte-doux);
	}
	@media (max-width: 560px) {
		.carte {
			padding: 1rem;
		}
	}
</style>
