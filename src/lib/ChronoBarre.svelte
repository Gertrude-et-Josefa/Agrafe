<script>
	import { chrono, demarrer, arreter, modifier, basculerEtiquette, confirmer } from '#lib/chrono.svelte.js';
	import { ref, projetsDuClient, creerProjet } from '#lib/referentiel.svelte.js';
	import { secondes, hms, hm, heure } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { tick } from 'svelte';

	/** @type {{ espaceId: string }} */
	let { espaceId } = $props();

	let erreur = $state('');
	let occupe = $state(false);
	let nouveauProjet = $state('');
	let saisieNote = $state('');
	let minuteurNote = null;
	/** @type {HTMLInputElement | undefined} */
	let champNote = $state();

	// Au démarrage, le curseur va directement dans la note : on peut taper sans cliquer
	async function lancer() {
		await agir(() => demarrer(espaceId));
		await tick();
		champNote?.focus();
	}

	let ecoule = $derived(chrono.enCours ? secondes(chrono.enCours.debut, new Date(chrono.maintenant)) : 0);
	let projets = $derived(chrono.enCours?.client_id ? projetsDuClient(chrono.enCours.client_id) : []);
	// Rappel : plus d'une heure depuis la dernière confirmation
	let rappel = $derived(
		chrono.enCours && chrono.maintenant - new Date(chrono.enCours.derniere_confirmation).getTime() > 3600_000
	);

	$effect(() => {
		// Recharge la note quand un autre chrono démarre
		saisieNote = chrono.enCours?.note ?? '';
	});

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

	async function ajouterProjet() {
		const nom = nouveauProjet.trim();
		if (!nom || !chrono.enCours?.client_id) return;
		await agir(async () => {
			const p = await creerProjet(chrono.enCours.client_id, nom);
			await modifier({ projet_id: p.id });
			nouveauProjet = '';
		});
	}
</script>

<section class="chrono" class:actif={!!chrono.enCours} aria-label="Chrono">
	{#if !chrono.enCours}
		<button class="bouton demarrer" disabled={occupe} onclick={lancer}>
			▶ Démarrer le chrono
		</button>
	{:else}
		<div class="ligne">
			<span class="temps" aria-live="off">{hms(ecoule)}</span>
			<span class="depuis">depuis {heure(chrono.enCours.debut)}</span>
			<button class="bouton arreter" disabled={occupe} onclick={() => agir(() => arreter())}>■ Arrêter</button>
		</div>

		<div class="champs">
			<label>
				Client
				<select
					value={chrono.enCours.client_id ?? ''}
					onchange={(e) => agir(() => modifier({ client_id: e.currentTarget.value || null, projet_id: null }))}
				>
					<option value="">Choisir…</option>
					{#each ref.clients as c (c.id)}<option value={c.id}>{c.nom}</option>{/each}
				</select>
			</label>

			<label>
				Projet
				<select
					value={chrono.enCours.projet_id ?? ''}
					disabled={!chrono.enCours.client_id}
					onchange={(e) => agir(() => modifier({ projet_id: e.currentTarget.value || null }))}
				>
					<option value="">{chrono.enCours.client_id ? 'Aucun' : "Choisir d'abord un client"}</option>
					{#each projets as p (p.id)}<option value={p.id}>#{p.nom}</option>{/each}
				</select>
			</label>

			{#if chrono.enCours.client_id}
				<form class="nouveau-projet" onsubmit={(e) => (e.preventDefault(), ajouterProjet())}>
					<label>
						Nouveau projet
						<input bind:value={nouveauProjet} placeholder="#nom" />
					</label>
					<button class="bouton secondaire" type="submit" disabled={!nouveauProjet.trim()}>Ajouter</button>
				</form>
			{/if}

			<label class="note">
				Note
				<input bind:this={champNote} bind:value={saisieNote} oninput={noteModifiee} placeholder="Ce que vous faites" />
			</label>
		</div>

		{#if ref.etiquettes.length}
			<div class="etiquettes" role="group" aria-label="Étiquettes">
				{#each ref.etiquettes as e (e.id)}
					<button
						type="button"
						class="etiquette"
						aria-pressed={chrono.etiquettes.includes(e.id)}
						onclick={() => agir(() => basculerEtiquette(e.id))}
					>
						{chrono.etiquettes.includes(e.id) ? '✓ ' : ''}{e.nom}
					</button>
				{/each}
			</div>
		{/if}

		{#if rappel}
			<div class="rappel" role="alertdialog" aria-label="Le chrono tourne toujours">
				<p>
					Le chrono tourne depuis {hm(ecoule / 60)}. Toujours en cours ?
				</p>
				<div class="actions">
					<button class="bouton" onclick={() => agir(confirmer)}>Oui, il continue</button>
					<button class="bouton secondaire" onclick={() => agir(() => arreter())}>Arrêter maintenant</button>
					<button
						class="bouton secondaire"
						onclick={() => agir(() => arreter(new Date(chrono.enCours.derniere_confirmation)))}
					>
						Arrêter à {heure(chrono.enCours.derniere_confirmation)}
					</button>
				</div>
			</div>
		{/if}
	{/if}

	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
</section>

<style>
	.chrono {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem;
	}
	.chrono.actif {
		border-color: var(--accent);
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
		font-size: 2rem;
		font-weight: 700;
		font-variant-numeric: tabular-nums;
		color: var(--encre);
	}
	.depuis {
		color: var(--texte-doux);
		margin-right: auto;
	}
	.champs {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
		gap: 0 1rem;
	}
	.champs label {
		margin-top: 0.75rem;
	}
	.champs select,
	.champs input {
		margin-top: 0.3rem;
		font-weight: 400;
	}
	.nouveau-projet {
		display: flex;
		align-items: flex-end;
		gap: 0.5rem;
	}
	.nouveau-projet label {
		flex: 1;
	}
	.note {
		grid-column: 1 / -1;
	}
	.etiquettes {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		margin-top: 0.75rem;
	}
	.etiquette {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.75rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: #fff;
		cursor: pointer;
	}
	.etiquette[aria-pressed='true'] {
		background: var(--accent-clair);
		border-color: var(--accent);
		font-weight: 600;
	}
	.rappel {
		margin-top: 1rem;
		padding: 0.75rem;
		border-radius: 8px;
		background: #fff6e5;
		border: 1px solid #e3b04b;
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
