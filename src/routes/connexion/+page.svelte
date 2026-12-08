<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { VERSION } from '#lib/version.js';
	import ChampMotDePasse from '#lib/ChampMotDePasse.svelte';

	/** @type {'connexion' | 'inscription' | 'oubli'} */
	let mode = $state('connexion');
	let nom = $state('');
	let email = $state('');
	let motDePasse = $state('');
	let enCours = $state(false);
	let erreur = $state('');
	let info = $state('');

	/** @param {'connexion' | 'inscription' | 'oubli'} m */
	function changerMode(m) {
		mode = m;
		erreur = '';
		info = '';
	}

	/** @param {SubmitEvent} e */
	async function valider(e) {
		e.preventDefault();
		enCours = true;
		erreur = '';
		info = '';
		try {
			if (mode === 'connexion') {
				const { error } = await supabase.auth.signInWithPassword({ email, password: motDePasse });
				if (error) throw error;
			} else if (mode === 'inscription') {
				const { data, error } = await supabase.auth.signUp({
					email,
					password: motDePasse,
					options: { data: { nom }, emailRedirectTo: `${location.origin}/` }
				});
				if (error) throw error;
				if (!data.session) {
					info = 'Compte créé. Cliquez sur le lien reçu par e-mail pour confirmer votre adresse, puis connectez-vous.';
					mode = 'connexion';
				}
			} else {
				const { error } = await supabase.auth.resetPasswordForEmail(email, {
					redirectTo: `${location.origin}/nouveau-mot-de-passe`
				});
				if (error) throw error;
				info = 'Si un compte existe avec cette adresse, vous allez recevoir un lien pour choisir un nouveau mot de passe.';
			}
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			enCours = false;
		}
	}
</script>

<main>
	<img class="logo" src="/marque/logo-complet.png" alt="Agrafe, le lien opérationnel" />

	<div class="carte">
		<h1>
			{#if mode === 'connexion'}Connexion{:else if mode === 'inscription'}Créer un compte{:else}Mot de passe oublié{/if}
		</h1>

		<form onsubmit={valider}>
			{#if mode === 'inscription'}
				<label for="nom">Prénom et nom</label>
				<input id="nom" bind:value={nom} autocomplete="name" required />
			{/if}

			<label for="email">E-mail</label>
			<input id="email" type="email" bind:value={email} autocomplete="email" required />

			{#if mode !== 'oubli'}
				<ChampMotDePasse
					id="mdp"
					bind:valeur={motDePasse}
					autocomplete={mode === 'inscription' ? 'new-password' : 'current-password'}
				/>
				{#if mode === 'inscription'}
					<p class="aide">8 caractères minimum.</p>
				{:else}
					<button type="button" class="lien oubli" onclick={() => changerMode('oubli')}>Mot de passe oublié ?</button>
				{/if}
			{/if}

			{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
			{#if info}<p class="message succes" role="status">{info}</p>{/if}

			<button class="bouton plein" type="submit" disabled={enCours}>
				{#if enCours}Un instant…
				{:else if mode === 'connexion'}Se connecter
				{:else if mode === 'inscription'}Créer mon compte
				{:else}Envoyer le lien{/if}
			</button>
		</form>

		{#if mode === 'connexion'}
			<button class="lien bas" onclick={() => changerMode('inscription')}>Pas encore de compte ? Créer un compte</button>
		{:else}
			<button class="lien bas" onclick={() => changerMode('connexion')}>
				{mode === 'inscription' ? 'Déjà un compte ? Se connecter' : 'Retour à la connexion'}
			</button>
		{/if}
	</div>

	<footer>Agrafe, par Gertrude & Josefa · version {VERSION}</footer>
</main>

<style>
	main {
		min-height: 100vh;
		display: flex;
		flex-direction: column;
		align-items: center;
		justify-content: center;
		padding: 1.5rem 1rem;
	}
	.logo {
		width: 200px;
		height: auto;
		margin-bottom: 1.5rem;
	}
	.carte {
		width: 100%;
		max-width: 420px;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: var(--ombre);
		padding: 1.75rem;
	}
	h1 {
		margin: 0 0 0.25rem;
		font-size: 1.35rem;
	}
	main :global(label) {
		font-weight: 500;
		color: var(--texte-doux);
	}
	.aide {
		margin: 0.35rem 0 0;
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	.oubli {
		display: block;
		margin: 0.6rem 0 0 auto;
		font-size: 0.9rem;
		font-weight: 600;
		text-decoration: none;
	}
	.plein {
		width: 100%;
		margin-top: 1.5rem;
		padding: 0.85rem;
	}
	.bas {
		display: block;
		margin: 1.1rem auto 0;
		font-weight: 600;
		text-decoration: none;
	}
	footer {
		margin-top: 1.5rem;
		font-size: 0.8rem;
		color: var(--texte-doux);
	}
</style>
