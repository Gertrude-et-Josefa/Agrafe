<script>
	import { supabase } from '#lib/supabase.js';
	import { auth, deconnexion } from '#lib/session.svelte.js';
	import { espaceActif } from '#lib/espace.svelte.js';
	import { enregistrement } from '#lib/enregistrement.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { VERSION } from '#lib/version.js';
	import ChampMotDePasse from '#lib/ChampMotDePasse.svelte';
	import { miseAJour, verifierMiseAJour, installerMiseAJour } from '#lib/miseajour.svelte.js';
	import { agendaDisponible, calendrierChoisi, listerCalendriers, choisirCalendrier } from '#lib/agenda.svelte.js';

	let actif = $derived(espaceActif());

	verifierMiseAJour(false);

	// Changer le mot de passe
	let changement = $state(false);
	let nouveau = $state('');
	let messageMdp = $state('');
	let erreur = $state('');

	/** @param {SubmitEvent} e */
	async function changerMotDePasse(e) {
		e.preventDefault();
		erreur = '';
		const { error } = await supabase.auth.updateUser({ password: nouveau });
		if (error) {
			erreur = messageErreur(error);
			return;
		}
		nouveau = '';
		changement = false;
		messageMdp = 'Mot de passe modifié.';
	}

	// Agenda Google : calendrier où vont les choses à faire mises à l'agenda
	/** @type {{ id: string, nom: string }[] | null} */
	let calendriers = $state(null);
	let chargementAgenda = $state(false);
	async function connecterAgenda() {
		erreur = '';
		chargementAgenda = true;
		try {
			calendriers = await listerCalendriers();
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			chargementAgenda = false;
		}
	}
	/** @param {string} id */
	async function choisirAgenda(id) {
		erreur = '';
		const cal = calendriers?.find((x) => x.id === id);
		try {
			await choisirCalendrier(cal ? { id: cal.id, nom: cal.nom } : null);
			calendriers = null;
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	// Supprimer mon compte : demande enregistrée, effective dans 30 jours
	let confirmationSuppression = $state(false);
	async function supprimerCompte() {
		erreur = '';
		const { error } = await supabase
			.from('profils')
			.update({ suppression_demandee_le: new Date().toISOString() })
			.eq('id', auth.session?.user?.id);
		if (error) {
			erreur = messageErreur(error);
			return;
		}
		confirmationSuppression = false;
		await deconnexion();
	}
</script>

<h1>Mon compte</h1>

<section class="carte">
	<div class="ligne">
		<span>Version</span>
		<strong>Agrafe {VERSION}</strong>
	</div>
	<div class="ligne">
		<span>Mise à jour</span>
		{#if miseAJour.etat === 'verification'}<span class="doux">Vérification…</span>
		{:else if miseAJour.etat === 'a-jour'}<span class="ok">À jour</span>
		{:else if miseAJour.etat === 'disponible'}<span class="alerte">Nouvelle version disponible ({miseAJour.disponible})</span>
		{:else if miseAJour.etat === 'erreur'}<span class="doux">Vérification impossible pour le moment</span>
		{:else}<span class="doux">…</span>{/if}
	</div>
	<button
		class="bouton secondaire large"
		disabled={miseAJour.enCours}
		onclick={() => (miseAJour.etat === 'disponible' ? installerMiseAJour() : verifierMiseAJour(false))}
	>
		{miseAJour.enCours ? 'Mise à jour…' : miseAJour.etat === 'disponible' ? 'Mettre à jour' : 'Rechercher une mise à jour'}
	</button>
	<button class="lien centre" onclick={installerMiseAJour}>Forcer la mise à jour</button>
</section>

<section class="carte">
	<div class="ligne">
		<span>Sauvegarde</span>
		{#if enregistrement.enCours}<span class="doux">🔃 Enregistrement…</span>
		{:else if enregistrement.erreur}<span class="alerte">⚠ Non enregistré</span>
		{:else}<span class="ok">✓ Enregistré</span>{/if}
	</div>
	<div class="ligne">
		<span>Nom</span>
		<span class="doux">{auth.session?.user?.user_metadata?.nom ?? ''}</span>
	</div>
	<div class="ligne">
		<span>E-mail</span>
		<span class="doux">{auth.session?.user?.email}</span>
	</div>
	<div class="ligne">
		<span>Espace</span>
		<span class="doux">{actif?.nom}</span>
	</div>
	<button class="ligne cliquable" onclick={() => ((changement = !changement), (messageMdp = ''))}>
		<span>Changer le mot de passe</span>
		<span class="doux">{messageMdp || ''} ›</span>
	</button>
	{#if changement}
		<form class="mdp" onsubmit={changerMotDePasse}>
			<ChampMotDePasse id="nouveau-mdp" label="Nouveau mot de passe" bind:valeur={nouveau} autocomplete="new-password" />
			<button class="bouton" type="submit" disabled={nouveau.length < 8}>Enregistrer</button>
		</form>
	{/if}
</section>

{#if agendaDisponible()}
	<section class="carte">
		<div class="ligne">
			<span>Agenda Google</span>
			{#if calendrierChoisi()}<span class="doux">{calendrierChoisi()?.nom}</span>{/if}
		</div>
		{#if calendriers}
			<label for="calendrier" class="visuellement-cache">Calendrier</label>
			<select id="calendrier" class="choix" value={calendrierChoisi()?.id ?? ''} onchange={(e) => choisirAgenda(e.currentTarget.value)}>
				<option value="">Aucun calendrier</option>
				{#each calendriers as cal (cal.id)}<option value={cal.id}>{cal.nom}</option>{/each}
			</select>
		{:else}
			<button class="bouton secondaire large" disabled={chargementAgenda} onclick={connecterAgenda}>
				{chargementAgenda ? 'Connexion…' : calendrierChoisi() ? 'Changer de calendrier' : 'Choisir un calendrier'}
			</button>
		{/if}
	</section>
{/if}

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

<button class="bouton secondaire large" onclick={deconnexion}>Se déconnecter</button>
<button class="bouton secondaire large danger" onclick={() => (confirmationSuppression = true)}>Supprimer mon compte</button>

{#if confirmationSuppression}
	<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && (confirmationSuppression = false)}>
		<div class="fenetre" role="alertdialog" aria-modal="true" aria-labelledby="titre-suppression">
			<h2 id="titre-suppression">Supprimer votre compte ?</h2>
			<p>Il sera supprimé dans 30 jours. Reconnectez-vous d'ici là pour annuler.</p>
			<div class="boutons">
				<button class="bouton secondaire" onclick={() => (confirmationSuppression = false)}>Annuler</button>
				<button class="bouton supprimer" onclick={supprimerCompte}>Supprimer</button>
			</div>
		</div>
	</div>
{/if}

<style>
	h1 {
		margin-top: 0;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.5rem 1.25rem 1rem;
		margin-bottom: 1rem;
		max-width: 640px;
	}
	.ligne {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 1rem;
		width: 100%;
		padding: 0.85rem 0;
		border-bottom: 1px solid var(--bord);
		font: inherit;
		color: var(--texte);
		text-decoration: none;
		background: none;
		border-left: 0;
		border-right: 0;
		border-top: 0;
		text-align: left;
	}
	.carte > .ligne:last-child {
		border-bottom: 0;
	}
	.cliquable {
		cursor: pointer;
	}
	.cliquable:hover span:first-child {
		text-decoration: underline;
	}
	.doux {
		color: var(--texte-doux);
	}
	.ok {
		color: var(--succes);
		font-weight: 600;
	}
	.alerte {
		color: var(--corail);
		font-weight: 600;
	}
	.large {
		display: flex;
		width: 100%;
		max-width: 640px;
		margin-top: 1rem;
	}
	.choix {
		width: 100%;
		margin-top: 1rem;
	}
	.centre {
		display: block;
		margin: 0.75rem auto 0;
		font-weight: 600;
		text-decoration: none;
	}
	.danger {
		border-color: var(--corail);
		color: var(--corail);
	}
	.mdp {
		display: flex;
		gap: 0.75rem;
		align-items: flex-end;
		padding: 0.5rem 0 1rem;
		border-bottom: 1px solid var(--bord);
	}
	.mdp :global(.mdp) {
		flex: 1;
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
		max-width: 420px;
	}
	.fenetre h2 {
		margin-top: 0;
	}
	.boutons {
		display: flex;
		justify-content: flex-end;
		gap: 0.5rem;
	}
	.supprimer {
		background: var(--corail);
		border-color: var(--corail);
		color: #fff;
	}
</style>
