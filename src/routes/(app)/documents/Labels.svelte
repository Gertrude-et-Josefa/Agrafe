<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { labels, chargerLabels, creerLabel, modifierLabel } from '#lib/labels.svelte.js';

	let erreur = $state('');
	let nouveau = $state('');

	$effect(() => {
		chargerLabels();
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
	/** @param {any} l @param {string} v */
	function renommer(l, v) {
		const nom = v.trim();
		if (nom && nom !== l.nom) agir(() => modifierLabel(l, { nom }));
	}
	function ajouter() {
		const nom = nouveau.trim();
		if (!nom) return;
		agir(async () => {
			await creerLabel(nom);
			nouveau = '';
		});
	}
</script>

{#if !labels.disponibles}
	<p class="message erreur">Labels : la base n'est pas encore à jour (migration 32 à passer dans Supabase).</p>
{:else}
	<section class="carte">
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		{#if labels.liste.length}
			<ul class="liste">
				{#each labels.liste as l (l.id)}
					<li>
						<label for="lb-{l.id}" class="visuellement-cache">Label</label>
						<input id="lb-{l.id}" value={l.nom} onchange={(e) => renommer(l, e.currentTarget.value)} />
						<button type="button" class="icone" aria-label="Supprimer {l.nom}" title="Supprimer" onclick={async () => (await confirmer(`Supprimer le label « ${l.nom} » ? Il part dans la corbeille pendant 30 jours.`)) && agir(() => modifierLabel(l, { deleted_at: new Date().toISOString() }))}>
							<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
						</button>
					</li>
				{/each}
			</ul>
		{/if}
		<form class="nouveau" onsubmit={(e) => (e.preventDefault(), ajouter())}>
			<label for="nl-nom" class="visuellement-cache">Label</label>
			<input id="nl-nom" bind:value={nouveau} placeholder="Label" />
			<button type="submit" class="bouton" disabled={!nouveau.trim()}>Ajouter</button>
		</form>
	</section>
{/if}

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.liste li {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		padding: 0.4rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.liste input {
		flex: 1;
		max-width: 24rem;
		padding: 0.45rem 0.6rem;
	}
	.icone {
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.nouveau {
		display: flex;
		flex-wrap: wrap;
		gap: 0.5rem;
		margin-top: 0.9rem;
	}
	.nouveau input {
		flex: 1;
		min-width: 10rem;
		max-width: 24rem;
	}
</style>
