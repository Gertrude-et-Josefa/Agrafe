<script>
	import { supabase } from '#lib/supabase.js';
	import { espaces } from '#lib/espace.svelte.js';
	import { ref, chargerReferentiel, archiver, supprimer, etiquettesActives } from '#lib/referentiel.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';

	let arrondi = $state(15);
	let objectifH = $state(3);
	let objectifM = $state(0);
	let taux = $state('');
	let info = $state('');
	let erreur = $state('');
	let nomEtiquette = $state('');
	let deplacement = $state(false);

	$effect(() => {
		arrondi = ref.reglages.arrondi_minutes ?? 15;
		const o = ref.reglages.objectif_jour_minutes ?? 180;
		objectifH = Math.floor(o / 60);
		objectifM = o % 60;
		taux = ref.reglages.taux_horaire ?? '';
	});

	/** @param {SubmitEvent} e */
	async function enregistrer(e) {
		e.preventDefault();
		info = '';
		erreur = '';
		const { error } = await supabase.from('reglages_temps').upsert(
			{
				espace_id: espaces.actifId,
				arrondi_minutes: Number(arrondi),
				objectif_jour_minutes: Number(objectifH) * 60 + Number(objectifM),
				taux_horaire: taux === '' ? null : Number(taux)
			},
			{ onConflict: 'espace_id' }
		);
		if (error) {
			erreur = messageErreur(error);
			return;
		}
		await chargerReferentiel(espaces.actifId);
		info = 'Réglages enregistrés.';
	}

	/** @param {SubmitEvent} e */
	async function ajouterEtiquette(e) {
		e.preventDefault();
		erreur = '';
		const { error } = await supabase
			.from('etiquettes')
			.insert({ espace_id: espaces.actifId, nom: nomEtiquette.trim(), compte_deplacement: deplacement });
		if (error) {
			erreur = error.code === '23505' ? 'Cette étiquette existe déjà.' : messageErreur(error);
			return;
		}
		nomEtiquette = '';
		deplacement = false;
		await chargerReferentiel(espaces.actifId);
	}

	/** @param {any} et */
	async function basculerDeplacement(et) {
		const { error } = await supabase.from('etiquettes').update({ compte_deplacement: !et.compte_deplacement }).eq('id', et.id);
		if (error) erreur = messageErreur(error);
		else await chargerReferentiel(espaces.actifId);
	}

	/** @param {string} id @param {boolean} [oui] */
	async function archiverEtiquette(id, oui = true) {
		try {
			await archiver('etiquettes', id, oui);
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {any} et */
	async function supprimerEtiquette(et) {
		if (!confirm(`Supprimer l'étiquette « ${et.nom} » ? Elle part dans la corbeille pendant 30 jours.`)) return;
		try {
			await supprimer('etiquettes', et.id);
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	let archivees = $derived(ref.etiquettes.filter((e) => e.archived_at));
</script>

<h1>Réglages des temps</h1>

<section class="carte">
	<h2>Temps et objectif</h2>
	<form onsubmit={enregistrer}>
		<label for="r-arrondi">Arrondi de chaque temps (tranche entamée)</label>
		<select id="r-arrondi" bind:value={arrondi}>
			<option value={1}>Aucun (à la minute)</option>
			<option value={5}>5 minutes</option>
			<option value={10}>10 minutes</option>
			<option value={15}>15 minutes</option>
			<option value={30}>30 minutes</option>
			<option value={60}>1 heure</option>
		</select>

		<fieldset>
			<legend>Objectif facturable par jour ouvré</legend>
			<div class="ligne">
				<label class="court">
					<input type="number" min="0" max="24" bind:value={objectifH} aria-label="Heures" /> h
				</label>
				<label class="court">
					<input type="number" min="0" max="59" step="5" bind:value={objectifM} aria-label="Minutes" /> min
				</label>
			</div>
		</fieldset>

		<label for="r-taux">Taux horaire par défaut (€)</label>
		<input id="r-taux" type="number" min="0" step="0.01" inputmode="decimal" bind:value={taux} />

		<button class="bouton" type="submit">Enregistrer</button>
		{#if info}<p class="message succes" role="status">{info}</p>{/if}
	</form>
</section>

<section class="carte">
	<h2>Étiquettes</h2>
	<ul class="etiquettes">
		{#each etiquettesActives() as et (et.id)}
			<li>
				<span>{et.nom}</span>
				<label class="case"><input type="checkbox" checked={et.compte_deplacement} onchange={() => basculerDeplacement(et)} /> Déplacement</label>
				<button class="lien" onclick={() => archiverEtiquette(et.id)}>Archiver</button>
				<button class="lien danger" onclick={() => supprimerEtiquette(et)}>Supprimer</button>
			</li>
		{:else}
			<li class="aide">Aucune étiquette.</li>
		{/each}
	</ul>
	{#if archivees.length}
		<p class="sous-titre">Archivées</p>
		<ul class="etiquettes">
			{#each archivees as et (et.id)}
				<li>
					<span class="doux">{et.nom}</span>
					<button class="lien" onclick={() => archiverEtiquette(et.id, false)}>Désarchiver</button>
					<button class="lien danger" onclick={() => supprimerEtiquette(et)}>Supprimer</button>
				</li>
			{/each}
		</ul>
	{/if}
	<form class="ajout" onsubmit={ajouterEtiquette}>
		<label for="e-nom" class="visuellement-cache">Nouvelle étiquette</label>
		<input id="e-nom" bind:value={nomEtiquette} placeholder="Nouvelle étiquette" required />
		<label class="case"><input type="checkbox" bind:checked={deplacement} /> Déplacement</label>
		<button class="bouton secondaire" type="submit">Ajouter</button>
	</form>
</section>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

<style>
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
	h1 {
		margin: 0 0 1rem;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		margin-bottom: 1rem;
	}
	h2 {
		margin: 0;
		font-size: 1.15rem;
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
	.ligne {
		display: flex;
		gap: 1rem;
	}
	.court {
		display: flex;
		align-items: center;
		gap: 0.4rem;
		margin: 0;
		font-weight: 400;
	}
	.court input {
		width: 5rem;
	}
	.aide {
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	form > .bouton {
		margin-top: 1rem;
	}
	.etiquettes {
		list-style: none;
		padding: 0;
		margin: 0.5rem 0;
	}
	.etiquettes li {
		display: flex;
		align-items: center;
		gap: 1rem;
		padding: 0.4rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.etiquettes li span {
		flex: 1;
	}
	.case {
		display: flex;
		align-items: center;
		gap: 0.35rem;
		margin: 0;
		font-weight: 400;
		white-space: nowrap;
	}
	.case input {
		width: auto;
	}
	.ajout {
		display: flex;
		gap: 0.75rem;
		align-items: center;
		flex-wrap: wrap;
	}
	.ajout input[type='text'],
	.ajout #e-nom {
		flex: 1;
		min-width: 180px;
	}
	.visuellement-cache {
		position: absolute;
		width: 1px;
		height: 1px;
		overflow: hidden;
		clip: rect(0 0 0 0);
	}
</style>
