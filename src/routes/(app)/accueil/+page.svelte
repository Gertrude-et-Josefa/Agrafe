<script>
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { secondes, hm, versChampJour } from '#lib/duree.js';
	import { ref, nomClient, nomEntreprise, clientsActifs } from '#lib/referentiel.svelte.js';
	import LigneTache from '#lib/LigneTache.svelte';
	import PanneauTache from '#lib/PanneauTache.svelte';
	import { agendaDisponible, calendrierChoisi, mettreAlAgenda, preparerAgenda } from '#lib/agenda.svelte.js';
	import { taches, tachesAccueil, creerTache, creerChose, modifierTache, libelleTache, statutCle, estFaite } from '#lib/taches.svelte.js';
	import { goto } from '$app/navigation';
	import { auth } from '#lib/session.svelte.js';
	import { chrono } from '#lib/chrono.svelte.js';
	import { hms } from '#lib/duree.js';
	import LigneGlissable from '#lib/LigneGlissable.svelte';
	import LigneChose from '#lib/LigneChose.svelte';
	import PanneauChose from '#lib/PanneauChose.svelte';
	import RechercheGlobale from './RechercheGlobale.svelte';
	import AgendaSemaine from '../taches/AgendaSemaine.svelte';
	import { suivi, auteur, modifierSuivi } from '#lib/suivi.svelte.js';
	import { optionsPartenaires, colonnesPartenaire } from '#lib/fiches.svelte.js';

	const MOIS = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];

	let erreur = $state('');
	/** @type {string | null} */
	let ouverte = $state(null);
	// Encart Agenda : replié par défaut, l'état est retenu sur cet appareil
	let agendaOuvert = $state((() => {
		try {
			return localStorage.getItem('agrafe-accueil-agenda') === '1';
		} catch {
			return false;
		}
	})());
	function basculerAgendaAccueil() {
		agendaOuvert = !agendaOuvert;
		try {
			localStorage.setItem('agrafe-accueil-agenda', agendaOuvert ? '1' : '0');
		} catch {
			/* stockage indisponible */
		}
	}
	const tache = $derived(taches.liste.find((t) => t.id === ouverte) ?? null);
	/** @type {string | null} */
	let choseOuverte = $state(null);
	// Ouverture demandée ailleurs (fin de chrono, « est faite ? » : oui)
	$effect(() => {
		const o = taches.aOuvrir;
		if (!o) return;
		taches.aOuvrir = null;
		if (o.tache) ((ouverte = o.tache), (choseOuverte = null));
		else if (o.chose) ((choseOuverte = o.chose), (ouverte = null));
	});
	const chose = $derived(taches.choses.find((c) => c.id === choseOuverte) ?? null);

	// Entreprises proposées : celles des clients actifs
	const entreprises = $derived.by(() => {
		const actifs = new Set(clientsActifs().map((c) => c.id));
		return ref.entreprises
			.filter((e) => !e.archived_at && actifs.has(e.client_id))
			.map((e) => ({ ...e, libelle: e.nom === nomClient(e.client_id) ? e.nom : `${nomClient(e.client_id)} · ${e.nom}` }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle, 'fr'));
	});
	const clientDe = (/** @type {string} */ id) => ref.entreprises.find((e) => e.id === id)?.client_id ?? null;
	// Chose à faire : un client ou un partenaire
	const entreprisesEtPartenaires = $derived([...entreprises.map((e) => ({ id: e.id, libelle: e.libelle })), ...optionsPartenaires()]);

	// ------------------------------------------------------------ tâches
	let formTache = $state(false);
	let nt = $state({ catalogue: '', entreprise: '', echeance: '' });
	const catalogue = $derived(taches.catalogue.filter((c) => !c.archived_at));
	const liste = $derived(tachesAccueil());

	async function ajouterTache() {
		const c = catalogue.find((x) => x.id === nt.catalogue);
		if (!c || !nt.entreprise) return;
		await agir(async () => {
			await creerTache({ espace_id: taches.espaceId, catalogue_id: c.id, nom: c.nom, entreprise_id: nt.entreprise, client_id: clientDe(nt.entreprise), echeance: nt.echeance || null });
			nt = { catalogue: '', entreprise: '', echeance: '' };
			formTache = false;
		});
	}

	// ------------------------------------------------------------ choses à faire
	let formChose = $state(false);
	let nc = $state({ titre: '', entreprise: '', echeance: '', agenda: false });
	const choses = $derived(taches.choses.filter((c) => !c.fait_le).sort((a, b) => (a.echeance ?? '9').localeCompare(b.echeance ?? '9')));

	async function ajouterChose() {
		if (!nc.titre.trim()) return;
		await agir(async () => {
			const partenaire = colonnesPartenaire(nc.entreprise);
			const c = await creerChose({
				espace_id: taches.espaceId,
				titre: nc.titre.trim(),
				entreprise_id: partenaire ? null : nc.entreprise || null,
				client_id: partenaire || !nc.entreprise ? null : clientDe(nc.entreprise),
				...(partenaire ?? {}),
				echeance: nc.echeance || null
			});
			const agendaDemande = nc.agenda;
			nc = { titre: '', entreprise: '', echeance: '', agenda: false };
			if (agendaDemande) await modifierTache('choses_a_faire', c.id, await mettreAlAgenda(c, true));
			formChose = false;
		});
	}

	/** @param {any} c */
	const faite = (c) => agir(() => modifierTache('choses_a_faire', c.id, { fait_le: new Date().toISOString() }));

	/** @param {string | null} d */
	const jourCourt = (d) => (d ? new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) : '');
	const auj = versChampJour(new Date());

	// ------------------------------------------------------------ finalisation et facturation
	/** @type {any[]} */
	let aFacturer = $state([]);
	$effect(() => {
		const espace = taches.espaceId;
		if (!espace) return;
		supabase
			.from('temps')
			.select('debut, fin, client_id, entreprise_id')
			.eq('espace_id', espace)
			.is('deleted_at', null)
			.not('fin', 'is', null)
			.eq('facturable', true)
			.eq('facture', false)
			.then(({ data, error }) => {
				if (error) erreur = messageErreur(error);
				else aFacturer = data ?? [];
			});
	});

	const finalisation = $derived.by(() => {
		/** @type {Map<string, { cle: string, client: string | null, entreprise: string | null, annee: number, mois: number, minutes: number, provisoires: any[] }>} */
		const lignes = new Map();
		/** @param {string | null} client @param {string | null} entreprise @param {Date} d */
		const ligne = (client, entreprise, d) => {
			const cle = `${entreprise ?? client ?? ''}|${d.getFullYear()}-${d.getMonth()}`;
			if (!lignes.has(cle)) lignes.set(cle, { cle, client, entreprise, annee: d.getFullYear(), mois: d.getMonth(), minutes: 0, provisoires: [] });
			return /** @type {any} */ (lignes.get(cle));
		};
		for (const t of aFacturer) ligne(t.client_id, t.entreprise_id, new Date(t.debut)).minutes += secondes(t.debut, t.fin) / 60;
		for (const t of taches.liste.filter((x) => x.provisoire))
			ligne(t.client_id ?? clientDe(t.entreprise_id), t.entreprise_id, new Date(t.fait_le ?? `${t.echeance}T00:00:00`)).provisoires.push(t);
		return [...lignes.values()].sort((a, b) => a.annee - b.annee || a.mois - b.mois || nomLigne(a).localeCompare(nomLigne(b), 'fr'));
	});
	/** Choix de dépliage faits à la main @type {Record<string, boolean>} */
	let moisDeplies = $state({});
	// Regroupement par mois : un mois sans justificatif à ajouter est replié par défaut
	const moisFinalisation = $derived.by(() => {
		/** @type {Map<string, { cle: string, annee: number, mois: number, lignes: any[], minutes: number, justificatifs: number }>} */
		const groupes = new Map();
		for (const l of finalisation) {
			const cle = `${l.annee}-${l.mois}`;
			if (!groupes.has(cle)) groupes.set(cle, { cle, annee: l.annee, mois: l.mois, lignes: [], minutes: 0, justificatifs: 0 });
			const g = /** @type {any} */ (groupes.get(cle));
			g.lignes.push(l);
			g.minutes += l.minutes;
			g.justificatifs += l.provisoires.length;
		}
		return [...groupes.values()].map((g) => ({ ...g, ouvert: moisDeplies[g.cle] ?? g.justificatifs > 0 }));
	});
	/** @param {any} g */
	const deplie = (g) => g.ouvert;

	/** @param {any} l */
	const nomLigne = (l) => (l.entreprise ? nomEntreprise(l.entreprise) : nomClient(l.client)) || 'Sans client';
	/** @param {any} l */
	const lienRapport = (l) => {
		const du = versChampJour(new Date(l.annee, l.mois, 1));
		const au = versChampJour(new Date(l.annee, l.mois + 1, 0));
		return `/temps/rapport?client=${l.client ?? ''}&du=${du}&au=${au}`;
	};

	// ------------------------------------------------------------ en-tête
	const prenom = $derived(String(auth.session?.user?.user_metadata?.nom ?? '').trim().split(/\s+/)[0] ?? '');
	const aujourdhui = new Date().toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' });
	const jourAffiche = aujourdhui.charAt(0).toUpperCase() + aujourdhui.slice(1);
	const enCours = $derived(taches.liste.filter((t) => !estFaite(t) && t.statut_id === statutCle('en_cours')?.id).length);
	const chosesDuJour = $derived(choses.some((c) => c.echeance === auj));
	const tachesDuJour = $derived(liste.some((t) => !estFaite(t) && t.echeance === auj));
	const aFaire = $derived(liste.filter((t) => !estFaite(t) && t.statut_id === statutCle('a_faire')?.id).length);
	const enAttente = $derived(taches.liste.filter((t) => !estFaite(t) && t.statut_id === statutCle('en_attente')?.id).length);
	// Filtre par statut depuis les indicateurs
	/** @type {'a_faire' | 'en_cours' | 'en_attente' | null} */
	let filtreStatut = $state(null);
	const listeAffichee = $derived.by(() => {
		if (!filtreStatut) return liste;
		const id = statutCle(filtreStatut)?.id;
		const base = filtreStatut === 'a_faire' ? liste : taches.liste;
		return base.filter((t) => !estFaite(t) && t.statut_id === id).sort((a, b) => (a.echeance ?? '9').localeCompare(b.echeance ?? '9'));
	});
	/** @param {'a_faire' | 'en_cours' | 'en_attente'} f */
	const filtrer = (f) => (filtreStatut = filtreStatut === f ? null : f);
	const ceMois = $derived.by(() => {
		const d = new Date();
		const debut = new Date(d.getFullYear(), d.getMonth(), 1).toISOString();
		return aFacturer.filter((t) => t.debut >= debut).reduce((s, t) => s + secondes(t.debut, t.fin) / 60, 0);
	});

	// ------------------------------------------------------------ messages et notes
	const initiales = (/** @type {string} */ nom) =>
		nom
			.split(/\s+/)
			.filter(Boolean)
			.slice(0, 2)
			.map((m) => m[0])
			.join('')
			.toUpperCase();
	/** @param {any} e */
	function titreFil(e) {
		if (e.cote === 'client') return `Nouveau message de ${nomClient(e.client_id)}`;
		if (e.type === 'message') return `Message envoyé à ${nomClient(e.client_id)}`;
		return `Nouvelle note laissée par ${auteur(e) || 'un membre'}`;
	}
	/** @param {any} e */
	function quandFil(e) {
		const d = new Date(e.created_at);
		const h = d.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
		const j = Math.round((new Date(new Date().toDateString()).getTime() - new Date(d.toDateString()).getTime()) / 86400000);
		if (j === 0) return `Aujourd'hui ${h}`;
		if (j === 1) return `Hier ${h}`;
		return `${d.toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' })} ${h}`;
	}
	/** @param {any} e */
	function ouvrirFil(e) {
		agir(async () => {
			await modifierSuivi(e, { lu_le: new Date().toISOString() });
			if (e.client_id) goto(`/clients/${e.client_id}?onglet=${e.entreprise_id ?? ''}&sous=suivi`);
		});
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
</script>

<div class="haut">
	<div>
		<h1>Bonjour{prenom ? ` ${prenom}` : ''}</h1>
		<p class="doux jour">{jourAffiche}</p>
	</div>
	<RechercheGlobale />
</div>

{#if chrono.enCours}
	<a class="bande" href="/temps">
		<span>
			<strong>Chrono en cours</strong>
			<span class="clair">{[chrono.enCours.entreprise_id ? nomEntreprise(chrono.enCours.entreprise_id) : nomClient(chrono.enCours.client_id), chrono.enCours.note].filter(Boolean).join(' · ')}</span>
		</span>
		<span class="compteur">{hms(secondes(chrono.enCours.debut, new Date(chrono.maintenant)))}</span>
	</a>
{/if}

{#if !taches.pret}
	<p class="doux">Chargement…</p>
{:else if !taches.disponible}
	<p class="message erreur">Tâches : la base n'est pas encore à jour (migration 11 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	<div class="indicateurs">
		<button type="button" class="indicateur" aria-pressed={filtreStatut === 'a_faire'} onclick={() => filtrer('a_faire')}><strong>{aFaire}</strong><span>Tâches à faire</span></button>
		<button type="button" class="indicateur" aria-pressed={filtreStatut === 'en_cours'} onclick={() => filtrer('en_cours')}><strong>{enCours}</strong><span>Tâches en cours</span></button>
		<button type="button" class="indicateur attente" aria-pressed={filtreStatut === 'en_attente'} onclick={() => filtrer('en_attente')}><strong>{enAttente}</strong><span>En attente du client</span></button>
		<div class="indicateur fort"><strong>{hms(Math.round(ceMois * 60))}</strong><span>À facturer ce mois</span></div>
	</div>

	<div class="disposition">
		<div class="colonne">
			<section class="carte agenda-accueil" class:replie={!agendaOuvert}>
				<button type="button" class="deplier" aria-expanded={agendaOuvert} onclick={basculerAgendaAccueil}>
					<h2>Agenda</h2>
					<svg class="chevron" class:retourne={agendaOuvert} viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M6 9l6 6 6-6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" /></svg>
				</button>
				{#if agendaOuvert}
					<div class="contenu-agenda">
						<AgendaSemaine
							ouverte={ouverte ?? choseOuverte}
							onouvrir={(t) => ((ouverte = ouverte === t.id ? null : t.id), (choseOuverte = null))}
							onouvrirChose={(c) => ((choseOuverte = choseOuverte === c.id ? null : c.id), (ouverte = null))}
						/>
					</div>
				{/if}
			</section>
			{#if suivi.nonLus.length}
				<section class="carte">
					<h2>Messages et notes</h2>
					<ul class="liste">
						{#each suivi.nonLus as e (e.id)}
							<li>
								<LigneGlissable id={'fil-' + e.id} onouvrir={() => ouvrirFil(e)} onlu={() => agir(() => modifierSuivi(e, { lu_le: new Date().toISOString() }))} onsupprimer={() => agir(() => modifierSuivi(e, { deleted_at: new Date().toISOString() }))}>
									<span class="fil">
										<span class="avatar" class:client={e.cote === 'client'} aria-hidden="true">{initiales(e.cote === 'client' ? nomClient(e.client_id) : auteur(e) === 'Moi' ? String(auth.session?.user?.user_metadata?.nom ?? 'Moi') : auteur(e))}</span>
										<span class="corps">
											<span class="titre-fil">{titreFil(e)} <span class="doux">· {nomEntreprise(e.entreprise_id)}</span></span>
											<span class="extrait">{e.texte}</span>
										</span>
										<span class="quand">{quandFil(e)}</span>
										<span class="non-lu" aria-label="Non lu"></span>
									</span>
								</LigneGlissable>
							</li>
						{/each}
					</ul>
				</section>
			{/if}

			<div class="deux">
			<section class="carte">
				<div class="entete">
					<h2>Tâches</h2>
					{#if filtreStatut}<button type="button" class="tous" onclick={() => (filtreStatut = null)}>Tous</button>{/if}
					<button class="plus" aria-label="Ajouter une tâche" aria-expanded={formTache} onclick={() => (formTache = !formTache)}>+</button>
				</div>
				{#if formTache}
					<form class="ajout" onsubmit={(e) => (e.preventDefault(), ajouterTache())}>
						<label for="nt-cat" class="visuellement-cache">Tâche</label>
						<div class="champ"><ChoixCreation id="nt-cat" bind:value={nt.catalogue} vide="Tâche" options={catalogue.map((c) => ({ id: c.id, libelle: c.nom }))} /></div>
						<label for="nt-ent" class="visuellement-cache">Entreprise</label>
						<div class="champ"><ChoixCreation id="nt-ent" bind:value={nt.entreprise} vide="Entreprise" options={entreprises} /></div>
						<label for="nt-ech" class="visuellement-cache">Échéance</label>
						<input id="nt-ech" type="date" class="date-vide-ios" class:vide={!nt.echeance} data-indication="Échéance" bind:value={nt.echeance} />
						<button class="bouton" type="submit" disabled={!nt.catalogue || !nt.entreprise}>Ajouter</button>
					</form>
				{/if}
				<ul class="liste">
					{#each listeAffichee as t (t.id)}
						<LigneTache {t} placeReveil={tachesDuJour} onouvrir={(x) => (ouverte = x.id)} onerreur={(m) => (erreur = m)} />
					{:else}
						<li class="vide">Aucune tâche.</li>
					{/each}
				</ul>
			</section>

			<section class="carte">
				<div class="entete">
					<h2>Choses à faire</h2>
					<button class="plus" aria-label="Ajouter une chose à faire" aria-expanded={formChose} onclick={() => (formChose = !formChose)}>+</button>
				</div>
				{#if formChose}
					<form class="ajout" onsubmit={(e) => (e.preventDefault(), ajouterChose())}>
						<label for="nc-titre" class="visuellement-cache">Chose à faire</label>
						<input id="nc-titre" class="large" bind:value={nc.titre} placeholder="Chose à faire" />
						<label for="nc-ent" class="visuellement-cache">Entreprise</label>
						<div class="champ"><ChoixCreation id="nc-ent" bind:value={nc.entreprise} vide="Sans client" options={entreprisesEtPartenaires} /></div>
						<label for="nc-ech" class="visuellement-cache">Échéance</label>
						<input id="nc-ech" type="date" class="date-vide-ios" class:vide={!nc.echeance} data-indication="Échéance" bind:value={nc.echeance} />
						{#if agendaDisponible() && calendrierChoisi()}
							<label class="case-agenda"><input type="checkbox" bind:checked={nc.agenda} onchange={(e) => e.currentTarget.checked && preparerAgenda()} /> Mettre à l'agenda</label>
						{/if}
						<button class="bouton" type="submit" disabled={!nc.titre.trim()}>Ajouter</button>
					</form>
				{/if}
				<ul class="liste">
					{#each choses as c (c.id)}
						<LigneChose {c} placeReveil={chosesDuJour} onouvrir={(x) => ((choseOuverte = x.id), (ouverte = null))} onerreur={(m) => (erreur = m)} />
					{:else}
						<li class="vide">Rien à faire.</li>
					{/each}
				</ul>
			</section>

			</div>

			<section class="carte">
				<h2>Finalisation et facturation</h2>
				{#if moisFinalisation.length}
					<div class="mois-liste">
						{#each moisFinalisation as g (g.cle)}
							<div class="mois-carte" class:ouvert={g.ouvert} class:alerte={g.justificatifs > 0}>
								<button type="button" class="mois-tete" aria-expanded={g.ouvert} onclick={() => (moisDeplies[g.cle] = !g.ouvert)}>
									<span class="chevron" aria-hidden="true"
										><svg viewBox="0 0 24 24" width="16" height="16"><path d="M9 6l6 6-6 6" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" /></svg></span
									>
									<span class="mois-titre">
										<span class="mois-nom">{MOIS[g.mois]} {g.annee}</span>
										<span class="mois-detail">{g.lignes.length} entreprise{g.lignes.length > 1 ? 's' : ''}</span>
									</span>
									<span class="mois-droite">
										{#if g.justificatifs}<span class="badge provisoire">{g.justificatifs} justificatif{g.justificatifs > 1 ? 's' : ''}</span>{/if}
										{#if g.minutes}<span class="mois-heures">{hms(Math.round(g.minutes * 60))}</span>{/if}
									</span>
								</button>
								{#if g.ouvert}
									<div class="defile">
										<table class="finalisation">
											<thead>
												<tr><th>Entreprise</th><th class="nombre">Heures</th><th>Statuts</th></tr>
											</thead>
											<tbody>
												{#each g.lignes as l (l.cle)}
													<tr>
														<td><a href={lienRapport(l)}>{nomLigne(l)}</a></td>
														<td class="nombre">{l.minutes ? hms(Math.round(l.minutes * 60)) : ''}</td>
														<td>
															<div class="statuts">
																{#if l.minutes}<span class="badge a-facturer">À facturer</span>{/if}
																{#each l.provisoires as t (t.id)}
																	<button class="badge provisoire" onclick={() => (ouverte = t.id)}>{libelleTache(t)} : justificatif</button>
																{/each}
															</div>
														</td>
													</tr>
												{/each}
											</tbody>
										</table>
									</div>
								{/if}
							</div>
						{/each}
					</div>
				{:else}
					<p class="vide">Rien à facturer.</p>
				{/if}
			</section>
		</div>
		{#if tache}
			<div class="cote"><PanneauTache t={tache} onfermer={() => (ouverte = null)} /></div>
		{:else if chose}
			<div class="cote"><PanneauChose c={chose} onfermer={() => (choseOuverte = null)} /></div>
		{/if}
	</div>
{/if}

<style>
	h1 {
		margin: 0;
	}
	.haut {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.75rem;
		margin-bottom: 1rem;
	}
	.jour {
		margin: 0.2rem 0 0;
	}
	.bande {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.75rem;
		padding: 1rem 1.25rem;
		margin-bottom: 1rem;
		border-radius: var(--rayon);
		background: var(--petrole);
		color: var(--carte);
		text-decoration: none;
	}
	.bande > span:first-child {
		display: flex;
		flex-direction: column;
	}
	.clair {
		opacity: 0.8;
	}
	.compteur {
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.8rem;
		color: var(--citron);
		font-variant-numeric: tabular-nums;
	}
	.indicateurs {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(160px, 1fr));
		gap: 1rem;
		margin-bottom: 1rem;
	}
	.indicateur {
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
		padding: 1rem 1.25rem;
		border-radius: var(--rayon);
		background: var(--carte);
		border: 1px solid var(--bord);
	}
	button.indicateur {
		font: inherit;
		text-align: left;
		color: inherit;
		cursor: pointer;
		transition:
			box-shadow 0.15s,
			border-color 0.15s;
	}
	button.indicateur:hover {
		box-shadow: 0 4px 12px rgb(3 45 50 / 0.08);
	}
	button.indicateur[aria-pressed='true'] {
		border-color: var(--petrole);
		box-shadow: inset 0 0 0 1px var(--petrole);
	}
	.tous {
		margin-left: auto;
		margin-right: 0.5rem;
		font: inherit;
		font-size: 0.85rem;
		font-weight: 600;
		padding: 0.25rem 0.75rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--gris-bleute);
		color: var(--petrole);
		cursor: pointer;
	}
	.indicateur strong {
		font-family: var(--police-titre);
		font-size: 1.8rem;
		color: var(--petrole);
	}
	.indicateur.attente {
		background: var(--erreur-fond);
	}
	.indicateur.fort {
		background: var(--citron);
		border-color: var(--citron);
	}
	.deux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 340px), 1fr));
		gap: 1rem;
		align-items: start;
	}
	.fil {
		display: flex;
		align-items: center;
		gap: 0.8rem;
		padding: 0.7rem 0.25rem;
		border-bottom: 1px solid var(--bord);
	}
	.avatar {
		flex: none;
		width: 2.2rem;
		height: 2.2rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		font-size: 0.8rem;
		font-weight: 700;
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.avatar.client {
		background: var(--erreur-fond);
	}
	.titre-fil {
		font-weight: 600;
		color: var(--petrole);
	}
	.titre-fil .doux {
		font-weight: 400;
	}
	.extrait {
		white-space: nowrap;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.quand {
		flex: none;
		font-size: 0.8rem;
		color: var(--texte-doux);
	}
	.non-lu {
		flex: none;
		width: 0.6rem;
		height: 0.6rem;
		border-radius: 50%;
		background: var(--corail);
	}
	.agenda-accueil.replie {
		padding-top: 0.6rem;
		padding-bottom: 0.6rem;
	}
	.deplier {
		width: 100%;
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 0.5rem;
		padding: 0;
		border: 0;
		background: none;
		color: inherit;
		font: inherit;
		cursor: pointer;
	}
	.deplier h2 {
		margin: 0;
	}
	.deplier:hover .chevron {
		color: var(--corail);
	}
	.chevron {
		color: var(--texte-doux);
		transition: transform 0.15s;
	}
	.chevron.retourne {
		transform: rotate(180deg);
	}
	.contenu-agenda {
		margin-top: 0.75rem;
	}
	.disposition {
		display: flex;
		flex-wrap: wrap;
		gap: 1rem;
		align-items: flex-start;
	}
	.colonne {
		flex: 999 1 420px;
		min-width: 0;
		display: flex;
		flex-direction: column;
		gap: 1rem;
	}
	/* Le panneau défile seul ; arrivé en bas, la page prend le relais pour amener tout le panneau à l'écran */
	.cote {
		flex: 1 1 340px;
		max-width: 440px;
		position: sticky;
		top: 1rem;
		max-height: calc(100vh - 2rem);
		overflow-y: auto;
		border-radius: var(--rayon);
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		min-width: 0;
	}
	.entete {
		display: flex;
		align-items: center;
		justify-content: space-between;
	}
	h2 {
		margin: 0 0 0.25rem;
		font-size: 1.05rem;
	}
	.plus {
		width: 2rem;
		height: 2rem;
		border-radius: 50%;
		border: 0;
		background: var(--corail);
		color: var(--petrole);
		font-size: 1.2rem;
		line-height: 1;
		cursor: pointer;
	}
	.plus {
		transition: transform 0.15s;
	}
	.plus[aria-expanded='true'] {
		transform: rotate(45deg);
	}
	.ajout {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		margin: 0.75rem 0;
	}
	.ajout select,
	.ajout input {
		flex: 1 1 10rem;
		width: auto;
		min-width: 0;
	}
	.ajout .champ {
		flex: 1 1 12rem;
		min-width: 0;
	}
	.ajout .large {
		flex-basis: 100%;
	}
	.ajout .case-agenda {
		flex-basis: 100%;
		display: flex;
		align-items: center;
		gap: 0.5rem;
		cursor: pointer;
	}
	.ajout .case-agenda input {
		flex: none;
		width: 1.1rem;
		height: 1.1rem;
		margin: 0;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.chose {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		padding: 0.6rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.reveil {
		flex: none;
		display: grid;
		place-items: center;
		color: var(--erreur);
	}
	.chose input {
		width: 1.1rem;
		height: 1.1rem;
		flex: none;
	}
	.corps {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-direction: column;
	}
	.sous,
	.vide,
	.doux {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.vide {
		padding: 0.6rem 0;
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
		padding: 0.55rem 0.5rem;
		border-bottom: 1px solid var(--bord);
		vertical-align: top;
	}
	th {
		font-size: 0.85rem;
		color: var(--texte-doux);
		font-weight: 600;
	}
	td a {
		color: inherit;
		font-weight: 600;
	}
	.nombre {
		text-align: right;
		white-space: nowrap;
	}
	.statuts {
		display: flex;
		flex-wrap: wrap;
		gap: 0.3rem;
	}
	.badge {
		display: inline-block;
		padding: 0.15rem 0.55rem;
		border-radius: 999px;
		font-size: 0.8rem;
		white-space: nowrap;
		border: 0;
		font-family: inherit;
	}
	.badge.retard {
		background: var(--erreur-fond);
		color: var(--corail);
	}
	.mois-liste {
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
	}
	.mois-carte {
		border: 1px solid var(--bord);
		border-left: 4px solid var(--citron);
		border-radius: var(--rayon);
		background: var(--carte);
		overflow: hidden;
		transition: box-shadow 0.15s;
	}
	.mois-carte.alerte {
		border-left-color: var(--corail);
	}
	.mois-carte:hover,
	.mois-carte.ouvert {
		box-shadow: 0 4px 14px rgb(3 45 50 / 0.08);
	}
	.mois-tete {
		width: 100%;
		display: flex;
		align-items: center;
		gap: 0.75rem;
		padding: 0.75rem 1rem;
		border: 0;
		background: none;
		font: inherit;
		color: var(--petrole);
		text-align: left;
		cursor: pointer;
	}
	.chevron {
		flex: none;
		width: 1.9rem;
		height: 1.9rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		background: var(--gris-bleute);
		transition:
			transform 0.2s,
			background 0.15s;
	}
	.mois-carte.ouvert .chevron {
		transform: rotate(90deg);
		background: var(--citron);
	}
	.mois-titre {
		display: flex;
		flex-direction: column;
		min-width: 0;
	}
	.mois-nom {
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.05rem;
	}
	.mois-detail {
		font-size: 0.8rem;
		color: var(--texte-doux);
	}
	.mois-droite {
		margin-left: auto;
		display: flex;
		flex-wrap: wrap;
		justify-content: flex-end;
		align-items: center;
		gap: 0.5rem;
	}
	.mois-heures {
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.1rem;
		font-variant-numeric: tabular-nums;
	}
	.mois-carte .defile {
		padding: 0 1rem 0.75rem;
		border-top: 1px solid var(--bord);
	}
	@media (prefers-reduced-motion: reduce) {
		.chevron {
			transition: none;
		}
	}
	.badge.a-facturer {
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.badge.provisoire {
		background: var(--corail);
		color: var(--carte);
		cursor: pointer;
	}
	@media (max-width: 800px) {
		.cote {
			position: static;
			max-width: none;
			max-height: none;
			overflow: visible;
			order: -1;
		}
	}
</style>
