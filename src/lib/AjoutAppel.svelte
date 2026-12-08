<script>
	import { supabase } from '#lib/supabase.js';
	import { ref, projetsDuClient } from '#lib/referentiel.svelte.js';
	import { heure } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';

	/**
	 * Saisie rapide d'un appel terminé : on donne l'heure de début,
	 * la fin est l'heure du clic sur « Enregistrer ».
	 * @type {{ espaceId: string, fermer: (change: boolean) => void }}
	 */
	let { espaceId, fermer } = $props();

	const p = (n) => String(n).padStart(2, '0');
	const ilYa10 = new Date(Date.now() - 10 * 60_000);

	let debut = $state(`${p(ilYa10.getHours())}:${p(ilYa10.getMinutes())}`);
	let clientId = $state('');
	let projetId = $state('');
	let note = $state('');
	// L'étiquette « téléphone » (ou « appel ») est cochée d'office si elle existe
	let etiquettes = $state(
		ref.etiquettes.filter((e) => /t[ée]l[ée]phone|appel/i.test(e.nom)).map((e) => e.id)
	);
	let erreur = $state('');
	let occupe = $state(false);
	let maintenant = $state(new Date());

	$effect(() => {
		const t = setInterval(() => (maintenant = new Date()), 15_000);
		return () => clearInterval(t);
	});

	let projets = $derived(clientId ? projetsDuClient(clientId) : []);

	/** Date de début : aujourd'hui à l'heure saisie (hier si l'heure est dans le futur) */
	function dateDebut(fin) {
		const [h, m] = debut.split(':').map(Number);
		const d = new Date(fin);
		d.setHours(h, m, 0, 0);
		if (d > fin) d.setDate(d.getDate() - 1);
		return d;
	}

	let dureeMinutes = $derived(Math.max(0, Math.round((maintenant.getTime() - dateDebut(maintenant).getTime()) / 60_000)));

	/** @param {string} id */
	function basculer(id) {
		etiquettes = etiquettes.includes(id) ? etiquettes.filter((e) => e !== id) : [...etiquettes, id];
	}

	/** @param {SubmitEvent} e */
	async function enregistrer(e) {
		e.preventDefault();
		const fin = new Date(); // l'heure du clic
		const d = dateDebut(fin);
		occupe = true;
		erreur = '';
		try {
			const { data, error } = await supabase
				.from('temps')
				.insert({
					espace_id: espaceId,
					debut: d.toISOString(),
					fin: fin.toISOString(),
					client_id: clientId || null,
					projet_id: projetId || null,
					note: note.trim() || null
				})
				.select('id')
				.single();
			if (error) throw error;
			if (etiquettes.length) {
				const { error: err } = await supabase
					.from('temps_etiquettes')
					.insert(etiquettes.map((etiquette_id) => ({ temps_id: data.id, etiquette_id, espace_id: espaceId })));
				if (err) throw err;
			}
			fermer(true);
		} catch (err) {
			erreur = messageErreur(err);
		} finally {
			occupe = false;
		}
	}
</script>

<div class="fond" role="presentation" onclick={(e) => e.target === e.currentTarget && fermer(false)}>
	<div class="fenetre" role="dialog" aria-modal="true" aria-labelledby="titre-appel">
		<h2 id="titre-appel">Ajouter un appel</h2>
		<form onsubmit={enregistrer}>
			<div class="horaires">
				<div>
					<label for="a-debut">Début de l'appel</label>
					<input id="a-debut" type="time" bind:value={debut} required />
				</div>
				<p class="fin">Fin : au moment d'enregistrer ({heure(maintenant)})<br /><strong>Durée : {dureeMinutes} min</strong></p>
			</div>

			<label for="a-client">Client</label>
			<select id="a-client" bind:value={clientId} onchange={() => (projetId = '')}>
				<option value="">Choisir…</option>
				{#each ref.clients as c (c.id)}<option value={c.id}>{c.nom}</option>{/each}
			</select>

			{#if clientId && projets.length}
				<label for="a-projet">Projet</label>
				<select id="a-projet" bind:value={projetId}>
					<option value="">Aucun</option>
					{#each projets as pr (pr.id)}<option value={pr.id}>#{pr.nom}</option>{/each}
				</select>
			{/if}

			<label for="a-note">Note</label>
			<input id="a-note" bind:value={note} placeholder="Objet de l'appel" />

			{#if ref.etiquettes.length}
				<div class="etiquettes" role="group" aria-label="Étiquettes">
					{#each ref.etiquettes as et (et.id)}
						<button type="button" class="etiquette" aria-pressed={etiquettes.includes(et.id)} onclick={() => basculer(et.id)}>
							{etiquettes.includes(et.id) ? '✓ ' : ''}{et.nom}
						</button>
					{/each}
				</div>
			{/if}

			{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

			<div class="actions">
				<button type="button" class="bouton secondaire" onclick={() => fermer(false)}>Annuler</button>
				<button type="submit" class="bouton" disabled={occupe}>Enregistrer</button>
			</div>
		</form>
	</div>
</div>

<style>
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
		max-width: 440px;
		max-height: 90vh;
		overflow: auto;
	}
	h2 {
		margin: 0;
	}
	.horaires {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 1rem;
		align-items: end;
	}
	.fin {
		margin: 0 0 0.3rem;
		font-size: 0.9rem;
		color: var(--texte-doux);
	}
	.fin strong {
		color: var(--encre);
	}
	.etiquettes {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		margin-top: 1rem;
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
	.actions {
		display: flex;
		justify-content: flex-end;
		gap: 0.5rem;
		margin-top: 1.5rem;
	}
</style>
