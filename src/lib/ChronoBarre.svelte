<script>
	import { confirmer as demanderConfirmation } from '#lib/confirmation.svelte.js';
	import { taches, libelleTache, estFaite, statutCle, changerStatut, marquerChose } from '#lib/taches.svelte.js';
	import { chrono, demarrer, arreter, modifier, basculerEtiquette, confirmer, pauser, reprendrePause, terminerPause, supprimerChrono } from '#lib/chrono.svelte.js';
	import { ref, projetsDuClient, creerProjet, creerClient, creerEtiquette, clientsActifs, entreprisesDuClient, entrepriseParDefaut, nomAffiche } from '#lib/referentiel.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import { secondes, hms, hm, heure } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { tick } from 'svelte';
	import { goto } from '$app/navigation';
	import NoteRapide from '#lib/NoteRapide.svelte';
	import { ouvrirClavier } from '#lib/clavier.js';
	import EtiquettesChoix from '#lib/EtiquettesChoix.svelte';
	import { nomEntreprise } from '#lib/referentiel.svelte.js';
	import { couleurClient, initiales, illustrationClient } from '#lib/couleurs.js';

	/** @type {{ espaceId: string }} */
	let { espaceId } = $props();

	let erreur = $state('');
	let occupe = $state(false);
	let saisieNote = $state('');
	let minuteurNote = null;
	/** @type {HTMLInputElement | undefined} */
	let champNote = $state();

	// Démarré depuis le bouton + : le curseur va dans la description
	$effect(() => {
		if (chrono.saisie && champNote) {
			chrono.saisie = false;
			champNote.focus();
			document.querySelectorAll('input[aria-hidden="true"]').forEach((e) => e !== champNote && e.remove());
		}
	});

	// Au démarrage, le curseur va directement dans la note : on peut taper sans cliquer
	async function lancer() {
		const retirer = ouvrirClavier();
		await agir(() => demarrer(espaceId));
		await tick();
		champNote?.focus();
		retirer();
	}

	let ecoule = $derived(chrono.enCours ? secondes(chrono.enCours.debut, new Date(chrono.maintenant)) : 0);
	let projets = $derived(
		chrono.enCours?.client_id
			? [...projetsDuClient(chrono.enCours.client_id), ...ref.projets.filter((p) => p.id === chrono.enCours?.projet_id && p.archived_at)]
			: []
	);
	// Entreprise : proposée seulement si le client en a plusieurs
	let entreprises = $derived(
		chrono.enCours?.client_id
			? [...entreprisesDuClient(chrono.enCours.client_id), ...ref.entreprises.filter((e) => e.id === chrono.enCours?.entreprise_id && e.archived_at)]
			: []
	);
	/** En changeant de client, on vide projet (et entreprise si la base la connaît) */
	const changementClient = (/** @type {string | null} */ id) =>
		ref.avecEntreprises ? { client_id: id, projet_id: null, entreprise_id: entrepriseParDefaut(id) } : { client_id: id, projet_id: null };
	let clients = $derived([...clientsActifs(), ...ref.clients.filter((c) => c.id === chrono.enCours?.client_id && c.archived_at)]);
	// Interrupteur « appel » : coche l'étiquette téléphone (créée au premier usage)
	let etiquetteTel = $derived(ref.etiquettes.find((e) => /^(t[ée]l[ée]phone|appel)$/i.test(e.nom.trim())));
	// Interrupteur « déplacement » : l'étiquette qui compte les déplacements (créée au premier usage)
	let etiquetteDep = $derived(ref.etiquettes.find((e) => e.compte_deplacement && !e.archived_at));
	/** @param {any} e */
	const cochee = (e) => !!e && chrono.etiquettes.includes(e.id);
	/** @param {'appel' | 'deplacement'} quoi */
	function basculerSpeciale(quoi) {
		agir(async () => {
			const e =
				quoi === 'appel'
					? (etiquetteTel ?? (await creerEtiquette('téléphone')))
					: (etiquetteDep ?? (await creerEtiquette('déplacement', true)));
			await basculerEtiquette(e.id);
		});
	}

	// Rappel : plus d'une heure depuis la dernière confirmation
	let rappel = $derived(
		chrono.enCours && chrono.maintenant - new Date(chrono.enCours.derniere_confirmation).getTime() > 3600_000
	);

	// Recharge la note seulement quand un autre chrono démarre
	let idChrono = null;
	$effect(() => {
		const c = chrono.enCours;
		if ((c?.id ?? null) !== idChrono) {
			idChrono = c?.id ?? null;
			saisieNote = c?.note ?? '';
		}
	});

	/** @param {string} nom */
	function projetDepuisNote(nom) {
		return agir(async () => {
			const p = await creerProjet(chrono.enCours.client_id, nom);
			await modifier({ projet_id: p.id });
		});
	}

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		occupe = true;
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			occupe = false;
		}
	}

	function noteModifiee() {
		clearTimeout(minuteurNote);
		minuteurNote = setTimeout(() => agir(() => modifier({ note: saisieNote || null })), 600);
	}


	/** Chrono lancé par erreur : suppression, avec confirmation s'il contient déjà des informations ou plus de 5 minutes */
	async function supprimerEnCours() {
		const c = chrono.enCours;
		if (!c) return;
		const rempli = !!(c.client_id || c.projet_id || c.entreprise_id || c.note?.trim() || chrono.etiquettes.length);
		if ((rempli || ecoule > 300) && !(await demanderConfirmation('Supprimer ce chrono ? Le temps ne sera pas enregistré.'))) return;
		agir(() => supprimerChrono());
	}

	/** Arrêter : si le chrono était lancé depuis une tâche, on propose de la marquer faite */
	/** @param {Date} [fin] */
	async function arreterAvecTache(fin) {
		const tacheId = chrono.enCours?.tache_id ?? chrono.pause?.tache_id;
		const choseId = chrono.enCours?.chose_id ?? chrono.pause?.chose_id;
		const c = choseId ? taches.choses.find((x) => x.id === choseId) : null;
		const t = tacheId ? taches.liste.find((x) => x.id === tacheId) : null;
		const faite = statutCle('faite');
		// Le chrono venait d'une tâche ou d'une chose à faire pas encore faite : on demande d'abord
		if (c && !c.fait_le) {
			question = { libelle: c.titre, entreprise: c.entreprise_id, fin, chose: c, tache: null };
			return;
		}
		if (t && faite && !estFaite(t)) {
			question = { libelle: libelleTache(t), entreprise: t.entreprise_id, fin, chose: null, tache: t };
			return;
		}
		await stopper(fin);
	}

	/** @param {Date} [fin] */
	async function stopper(fin) {
		if (chrono.enCours) await arreter(fin);
		else await terminerPause();
	}

	/** @type {{ libelle: string, entreprise: string | null, fin?: Date, chose: any, tache: any } | null} */
	let question = $state(null);

	/** Réponse à « est faite ? » : oui, non, ou annuler (le chrono continue) @param {'oui' | 'non' | 'annuler'} r */
	async function repondre(r) {
		const q = question;
		question = null;
		if (!q || r === 'annuler') return;
		await agir(async () => {
			await stopper(q.fin);
			if (r !== 'oui') return;
			if (q.chose) await marquerChose(q.chose, true);
			const faite = statutCle('faite');
			if (q.tache && faite) await changerStatut(q.tache, faite.id);
			// on ouvre la tâche pour y déposer les justificatifs
			taches.aOuvrir = q.tache ? { tache: q.tache.id } : { chose: q.chose.id };
			const ici = location.pathname;
			if (!(ici.startsWith('/accueil') || (q.tache && ici.startsWith('/taches')))) await goto('/accueil');
		});
	}
</script>

<section class="chrono" class:actif={!!chrono.enCours} aria-label="Chrono">
	{#if !chrono.enCours && chrono.pause}
		<div class="en-pause">
			<span class="pause-titre">⏸ En pause depuis {heure(chrono.pause.depuis)}</span>
			<span class="pause-quoi">{[nomAffiche(chrono.pause), chrono.pause.note].filter(Boolean).join(' · ')}</span>
			<button class="bouton demarrer" disabled={occupe} onclick={() => agir(reprendrePause)}>▶ Reprendre</button>
			<button class="lien" onclick={() => agir(() => arreterAvecTache())}>Terminer</button>
		</div>
	{:else if !chrono.enCours}
		<button class="bouton demarrer" disabled={occupe} onclick={lancer}>
			▶ Démarrer le chrono
		</button>
	{:else}
		<div class="ligne">
			<span class="temps" aria-live="off">{hms(ecoule)}</span>
			<span class="depuis">depuis {heure(chrono.enCours.debut)}</span>
			{#each [{ quoi: 'appel', icone: '📞', titre: 'Appel téléphonique', e: etiquetteTel }, { quoi: 'deplacement', icone: '🚗', titre: 'Déplacement', e: etiquetteDep }] as b (b.quoi)}
				<button
					type="button"
					class="interrupteur"
					role="switch"
					aria-checked={cochee(b.e)}
					aria-label={b.titre}
					title={b.titre}
					onclick={() => basculerSpeciale(/** @type {'appel' | 'deplacement'} */ (b.quoi))}
				>
					<span class="icone" aria-hidden="true">{b.icone}</span>
					<span class="glissiere"><span class="bouton-rond"></span></span>
				</button>
			{/each}
			<button
				type="button"
				class="interrupteur facturable"
				role="switch"
				aria-checked={chrono.enCours.facturable !== false}
				aria-label="Facturable"
				title="Facturable"
				onclick={() => agir(() => modifier({ facturable: chrono.enCours?.facturable === false }))}
			>
				<span class="icone" aria-hidden="true">€</span>
				<span class="glissiere"><span class="bouton-rond"></span></span>
			</button>
			<button class="bouton secondaire pause" disabled={occupe} onclick={() => agir(pauser)}>⏸ Pause</button>
			<button class="bouton arreter" disabled={occupe} onclick={() => agir(() => arreterAvecTache())}>■ Arrêter</button>
		</div>

		<div class="champs">
			<div>
				<label for="chrono-client">Client</label>
				<ChoixCreation
					id="chrono-client"
					value={chrono.enCours.client_id ?? ''}
					options={clients.map((c) => ({ id: c.id, libelle: c.nom, detail: entreprisesDuClient(c.id).map((e) => e.nom).join(', ') }))}
					vide="Choisir…"
					nouveau="Nouveau client"
					oncreer={async (nom) => (await creerClient(nom)).id}
					onchoix={(id) => agir(() => modifier(changementClient(id || null)))}
				/>
			</div>

			<div>
				<label for="chrono-projet">Projet</label>
				<ChoixCreation
					id="chrono-projet"
					value={chrono.enCours.projet_id ?? ''}
					options={projets.map((p) => ({ id: p.id, libelle: '#' + p.nom }))}
					vide={chrono.enCours.client_id ? 'Aucun' : "Choisir d'abord un client"}
					disabled={!chrono.enCours.client_id}
					nouveau="Nouveau projet"
					oncreer={async (nom) => (await creerProjet(chrono.enCours.client_id, nom)).id}
					onchoix={(id) => agir(() => modifier({ projet_id: id || null }))}
				/>
			</div>

			{#if entreprises.length > 1}
				<div>
					<label for="chrono-entreprise">Entreprise</label>
					<select
						id="chrono-entreprise"
						value={chrono.enCours.entreprise_id ?? ''}
						onchange={(e) => agir(() => modifier({ entreprise_id: e.currentTarget.value || null }))}
					>
						<option value="">Non précisée</option>
						{#each entreprises as en (en.id)}<option value={en.id}>{en.nom}</option>{/each}
					</select>
				</div>
			{/if}

			<label class="note">
				Description
				<NoteRapide
					bind:champ={champNote}
					bind:value={saisieNote}
					clientId={chrono.enCours.client_id}
					etiquettes={chrono.etiquettes}
					onclient={(id, ent) => agir(() => modifier({ ...changementClient(id), ...(ent && ref.avecEntreprises ? { entreprise_id: ent } : {}) }))}
					onprojet={(id) => agir(() => modifier({ projet_id: id }))}
					onnouveauprojet={projetDepuisNote}
					onnouveauclient={(nom) =>
						agir(async () => {
							const c = await creerClient(nom);
							await modifier(changementClient(c.id));
						})}
					onetiquette={(id) => agir(() => basculerEtiquette(id))}
					onmodifie={noteModifiee}
				/>
			</label>
		</div>

		<div class="bas">
			<EtiquettesChoix selection={chrono.etiquettes} exclure={[etiquetteTel?.id, etiquetteDep?.id]} onbascule={(id) => agir(() => basculerEtiquette(id))} />
			<button type="button" class="lien supprimer" onclick={supprimerEnCours}>Supprimer</button>
		</div>

		{#if rappel}
			<div class="rappel" role="alertdialog" aria-label="Le chrono tourne toujours">
				<p>
					Le chrono tourne depuis {hm(ecoule / 60)}. Toujours en cours ?
				</p>
				<div class="actions">
					<button class="bouton" onclick={() => agir(confirmer)}>Oui, il continue</button>
					<button class="bouton secondaire" onclick={() => agir(() => arreterAvecTache())}>Arrêter maintenant</button>
					<button
						class="bouton secondaire"
						onclick={() => agir(() => arreterAvecTache(new Date(chrono.enCours.derniere_confirmation)))}
					>
						Arrêter à {heure(chrono.enCours.derniere_confirmation)}
					</button>
				</div>
			</div>
		{/if}
	{/if}

	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
</section>

<svelte:window onkeydown={(e) => question && e.key === 'Escape' && repondre('annuler')} />

{#if question}
	<div class="voile" role="presentation" onclick={(e) => e.target === e.currentTarget && repondre('annuler')}>
		<div class="question" role="alertdialog" aria-modal="true" aria-labelledby="question-titre">
			{#if question.entreprise}
				{@const e = ref.entreprises.find((x) => x.id === question?.entreprise)}
				{#if illustrationClient(e?.client_id)}
					<img class="question-rond" src={illustrationClient(e?.client_id)} alt="" />
				{:else}
					<span class="question-rond" style:background={couleurClient(e?.client_id)} aria-hidden="true">{initiales(nomEntreprise(question.entreprise))}</span>
				{/if}
			{:else}
				<span class="question-rond" aria-hidden="true">✓</span>
			{/if}
			<h2 id="question-titre">« {question.libelle} » est faite ?</h2>
			{#if question.entreprise}<p class="question-ent">{nomEntreprise(question.entreprise)}</p>{/if}
			<div class="question-boutons">
				<!-- svelte-ignore a11y_autofocus -->
				<button type="button" class="bouton" autofocus onclick={() => repondre('oui')}>Oui</button>
				<button type="button" class="bouton secondaire" onclick={() => repondre('non')}>Non</button>
			</div>
			<button type="button" class="lien question-annuler" onclick={() => repondre('annuler')}>Annuler</button>
		</div>
	</div>
{/if}

<style>
	.voile {
		position: fixed;
		inset: 0;
		z-index: 100;
		display: grid;
		place-items: center;
		padding: 1rem;
		background: rgb(3 45 50 / 0.45);
		backdrop-filter: blur(3px);
		animation: voile-arrivee 0.2s ease-out;
	}
	.question {
		width: min(100%, 380px);
		display: flex;
		flex-direction: column;
		align-items: center;
		gap: 0.5rem;
		padding: 1.75rem 1.5rem 1.25rem;
		background: var(--carte);
		border-radius: calc(var(--rayon) * 1.5);
		box-shadow: 0 24px 48px rgb(3 45 50 / 0.25);
		text-align: center;
		animation: question-arrivee 0.3s cubic-bezier(0.34, 1.4, 0.64, 1);
	}
	img.question-rond {
		object-fit: cover;
	}
	.question-rond {
		width: 64px;
		height: 64px;
		margin-bottom: 0.4rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		background: var(--citron);
		color: var(--client-texte);
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.35rem;
		box-shadow: 0 0 0 6px var(--accent-clair);
	}
	.question h2 {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.2rem;
		line-height: 1.3;
		color: var(--petrole);
		overflow-wrap: anywhere;
	}
	.question-ent {
		margin: 0;
		color: var(--texte-doux);
		font-size: 0.92rem;
	}
	.question-boutons {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 0.6rem;
		width: 100%;
		margin-top: 0.9rem;
	}
	.question-boutons .bouton {
		width: 100%;
		justify-content: center;
	}
	.question-annuler {
		margin-top: 0.4rem;
		color: var(--texte-doux);
	}
	@keyframes voile-arrivee {
		from {
			opacity: 0;
		}
	}
	@keyframes question-arrivee {
		from {
			opacity: 0;
			transform: translateY(12px) scale(0.96);
		}
	}
	@media (prefers-reduced-motion: reduce) {
		.voile,
		.question {
			animation: none;
		}
	}
	.bas {
		display: flex;
		flex-wrap: wrap;
		align-items: flex-start;
		gap: 0.75rem;
	}
	.bas :global(> :first-child) {
		flex: 1;
		min-width: 0;
	}
	.supprimer {
		margin-left: auto;
		color: var(--erreur);
		font-size: 0.9rem;
		align-self: center;
	}
	.chrono {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem;
	}
	.chrono.actif {
		border-color: var(--petrole);
		box-shadow: inset 4px 0 0 var(--citron);
	}
	.arreter {
		background: var(--petrole);
		border-color: var(--petrole);
		color: #fff;
	}
	.en-pause {
		display: grid;
		gap: 0.5rem;
		justify-items: center;
		text-align: center;
	}
	.pause-titre {
		font-family: var(--police-titre);
		font-size: 1.2rem;
		font-weight: 600;
	}
	.pause-quoi {
		color: var(--texte-doux);
	}
	.demarrer {
		width: 100%;
		font-size: 1.1rem;
		padding: 0.9rem;
	}
	.ligne {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		flex-wrap: wrap;
	}
	.temps {
		font-family: var(--police-titre);
		font-size: 2.2rem;
		font-weight: 600;
		font-variant-numeric: tabular-nums;
		color: var(--encre);
	}
	.depuis {
		color: var(--texte-doux);
		margin-right: auto;
	}
	.interrupteur {
		display: inline-flex;
		align-items: center;
		gap: 0.45rem;
		background: none;
		border: 0;
		padding: 0.25rem;
		cursor: pointer;
		font-size: 1.2rem;
	}
	.glissiere {
		position: relative;
		width: 2.6rem;
		height: 1.5rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		border: 1px solid var(--bord);
		transition: background 0.15s ease;
	}
	.bouton-rond {
		position: absolute;
		top: 2px;
		left: 2px;
		width: calc(1.5rem - 6px);
		height: calc(1.5rem - 6px);
		border-radius: 50%;
		background: #fff;
		box-shadow: 0 1px 2px rgb(0 0 0 / 0.25);
		transition: transform 0.15s ease;
	}
	.interrupteur[aria-checked='true'] .glissiere {
		background: var(--corail);
		border-color: var(--corail);
	}
	.facturable[aria-checked='true'] .glissiere {
		background: var(--citron);
		border-color: var(--citron);
	}
	.facturable .icone {
		font-weight: 700;
		color: var(--petrole);
	}
	.interrupteur[aria-checked='true'] .bouton-rond {
		transform: translateX(1.1rem);
	}
	.champs {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
		gap: 0 1rem;
	}
	.champs > div {
		margin-top: 0.75rem;
	}
	.champs select,
	.champs input {
		margin-top: 0.3rem;
		font-weight: 400;
	}
	.note {
		grid-column: 1 / -1;
	}
	.rappel {
		margin-top: 1rem;
		padding: 0.75rem;
		border-radius: 8px;
		background: color-mix(in srgb, var(--corail) 10%, white);
		border: 1px solid var(--corail);
	}
	.rappel p {
		margin: 0 0 0.5rem;
		font-weight: 600;
	}
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
	}
</style>
