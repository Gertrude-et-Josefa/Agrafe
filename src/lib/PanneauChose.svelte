<script>
	import { partenaireDeChose, lienPartenaire } from '#lib/fiches.svelte.js';
	import { imagesCollees } from '#lib/imagesCollees.js';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { nomEntreprise, nomClient, ref } from '#lib/referentiel.svelte.js';
	import { taches, modifierTache, ouvrirFichier } from '#lib/taches.svelte.js';
	import { agenda, agendaDisponible, calendrierChoisi, mettreAlAgenda, suivreAgenda, preparerAgenda } from '#lib/agenda.svelte.js';
	import { auth } from '#lib/session.svelte.js';
	import BlocNotes from '#lib/BlocNotes.svelte';
	import SaisieTemps from '#lib/SaisieTemps.svelte';
	import TempsFormulaire from '#lib/TempsFormulaire.svelte';
	import { chrono } from '#lib/chrono.svelte.js';
	import { chronoSurChose } from '#lib/taches.svelte.js';
	import { hms, secondes } from '#lib/duree.js';
	import { suivi, chargerParChose, deposer as deposerSuivi, modifierSuivi } from '#lib/suivi.svelte.js';

	/**
	 * Détail d'une chose à faire : titre, échéance, note et fichiers.
	 * @type {{ c: any, onfermer: () => void }}
	 */
	let { c, onfermer } = $props();
	/** @type {any} */
	let blocNotes = $state();
	// Enregistrer : la note en cours de saisie est déposée, puis le panneau se ferme (la chose reste à faire)
	async function enregistrer() {
		try {
			await blocNotes?.deposer();
			onfermer();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	let erreur = $state('');
	let envoi = $state(false);
	/** @type {any[]} */
	let fichiers = $state([]);
	/** @type {string | null} */
	let renomme = $state(null);
	let nomFichier = $state('');
	/** @type {HTMLElement | undefined} */
	let zone = $state();
	// Sur téléphone, le panneau s'affiche en haut : on le montre
	$effect(() => {
		void c.id;
		if (zone && window.innerWidth < 800) zone.scrollIntoView({ behavior: 'smooth', block: 'start' });
	});

	$effect(() => {
		chargerParChose(c.id);
	});

	// Temps passés sur la chose à faire (chrono ou saisie)
	/** @type {any[]} */
	let temps = $state([]);
	/** @type {any} */
	let tempsEdite = $state(null);
	let rechargement = $state(0);
	$effect(() => {
		const id = c.id;
		void rechargement;
		void chrono.version;
		supabase
			.from('temps')
			.select('*, temps_etiquettes(etiquette_id)')
			.eq('chose_id', id)
			.is('deleted_at', null)
			.order('debut')
			.then(({ data }) => (temps = data ?? []));
	});
	const totalTemps = $derived(temps.reduce((s, x) => s + (x.fin ? secondes(x.debut, x.fin) : 0), 0));
	/** @param {any} x */
	const quandTemps = (x) => {
		const d = new Date(x.debut);
		const h = (/** @type {Date} */ v) => v.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
		return `${d.toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' })} · ${h(d)}${x.fin ? `-${h(new Date(x.fin))}` : ''}`;
	};

	$effect(() => {
		const id = c.id;
		supabase
			.from('fichiers')
			.select('*')
			.eq('chose_id', id)
			.is('deleted_at', null)
			.order('created_at')
			.then(({ data }) => (fichiers = data ?? []));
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

	/** @param {Record<string, any>} valeurs */
	const maj = (valeurs) =>
		agir(async () => {
			await modifierTache('choses_a_faire', c.id, valeurs);
			Object.assign(c, valeurs);
			if (!taches.choses.includes(c)) suivreAgenda(c, valeurs);
		});

	let agendaEnCours = $state(false);
	/** @param {boolean} oui */
	const basculerAgenda = (oui) =>
		agir(async () => {
			agendaEnCours = true;
			try {
				const valeurs = await mettreAlAgenda(c, oui);
				await modifierTache('choses_a_faire', c.id, valeurs);
				Object.assign(c, valeurs);
			} finally {
				agendaEnCours = false;
			}
		});

	/** @param {Event} e */
	function deposer(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		televerser([...(input.files ?? [])]).then(() => (input.value = ''));
	}

	/** Image collée dans la note : déposée comme fichier @param {ClipboardEvent} e */
	function coller(e) {
		const images = imagesCollees(e);
		if (!images.length) return;
		e.preventDefault();
		televerser(images);
	}

	/** @param {File[]} liste */
	async function televerser(liste) {
		if (!liste.length) return;
		envoi = true;
		await agir(async () => {
			for (const f of liste) {
				const chemin = `${c.espace_id}/${crypto.randomUUID()}/${f.name.replace(/[^\w.\-]+/g, '_')}`;
				const { error } = await supabase.storage.from('fichiers').upload(chemin, f, { contentType: f.type || undefined });
				if (error) throw error;
				const { data, error: e2 } = await supabase
					.from('fichiers')
					.insert({ espace_id: c.espace_id, chemin, nom: f.name, taille: f.size, type: f.type || null, chose_id: c.id })
					.select()
					.single();
				if (e2) throw e2;
				fichiers = [...fichiers, data];
			}
		});
		envoi = false;
	}

	/** @param {any} f */
	function renommer(f) {
		const nom = nomFichier.trim();
		if (!nom) return;
		agir(async () => {
			const { error } = await supabase.from('fichiers').update({ nom }).eq('id', f.id);
			if (error) throw error;
			f.nom = nom;
			renomme = null;
		});
	}

	const clientFiche = $derived(c.client_id ?? ref.entreprises.find((e) => e.id === c.entreprise_id)?.client_id ?? null);
	const lieA = $derived(c.entreprise_id ? nomEntreprise(c.entreprise_id) : c.client_id ? nomClient(c.client_id) : partenaireDeChose(c));
</script>

{#snippet crayon()}
	<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
{/snippet}

<section class="panneau" aria-labelledby="titre-chose" bind:this={zone}>
	<div class="tete">
		<label for="titre-chose" class="visuellement-cache">Chose à faire</label>
		<input id="titre-chose" class="titre-champ" value={c.titre} onchange={(e) => e.currentTarget.value.trim() && maj({ titre: e.currentTarget.value.trim() })} />
		<button class="fermer" aria-label="Fermer" onclick={onfermer}>×</button>
	</div>
	{#if lieA}
		<p class="sous">
			{#if clientFiche}<a class="vers-fiche" href="/clients/{clientFiche}{c.entreprise_id ? `?onglet=${c.entreprise_id}` : ''}">{lieA}</a>{:else if lieA}<a class="vers-fiche" href={lienPartenaire(c)}>{lieA}</a>{/if}
		</p>
	{/if}

	<div class="bloc">
		<label for="ech-chose" class="titre">Échéance</label>
		<input id="ech-chose" type="date" value={c.echeance ?? ''} onchange={(e) => maj({ echeance: e.currentTarget.value || null })} />
		{#if agendaDisponible() && (calendrierChoisi() || c.agenda_evenement)}
			<label class="agenda">
				<input
					type="checkbox"
					checked={!!c.agenda_evenement}
					disabled={agendaEnCours || (!!c.agenda_evenement && c.agenda_par !== auth.session?.user?.id)}
					onchange={(e) => (e.currentTarget.checked && preparerAgenda(), basculerAgenda(e.currentTarget.checked))}
				/>
				Mettre à l'agenda
			</label>
		{/if}
	</div>

	<div class="bloc">
		<span class="titre">Temps</span>
		{#if temps.length}<p class="valeur">{hms(Math.round(totalTemps))}</p>{/if}
		<div class="boutons-temps">
			{#if !c.fait_le}
				<button type="button" class="bouton secondaire petit" onclick={() => agir(() => chronoSurChose(c))}>▶ Lancer le chrono</button>
			{/if}
			<SaisieTemps
				espaceId={c.espace_id}
				lien={{ client_id: c.client_id ?? ref.entreprises.find((e) => e.id === c.entreprise_id)?.client_id ?? null, entreprise_id: c.entreprise_id ?? null, chose_id: c.id, note: c.titre }}
			/>
		</div>
		{#if temps.length}
			<ul class="temps-liste">
				{#each temps as x (x.id)}
					<li class="temps-ligne">
						<span class="quand">{quandTemps(x)}</span>
						<strong>{x.fin ? hms(secondes(x.debut, x.fin)) : 'en cours'}</strong>
						{#if x.fin}<button type="button" class="icone" aria-label="Modifier ce temps" title="Modifier" onclick={() => (tempsEdite = x)}>{@render crayon()}</button>{/if}
					</li>
				{/each}
			</ul>
		{/if}
	</div>

	<div class="bloc">
		<label for="note-chose" class="titre">Note</label>
		<BlocNotes
			bind:this={blocNotes}
			id="note-chose"
			cleBrouillon="agrafe-brouillon-chose-{c.id}"
			noteFiche={c.note}
			notes={suivi.parChose[c.id] ?? []}
			avecType={!!c.entreprise_id}
			ondeposer={(texte, type, images) => agir(() => deposerSuivi({ entrepriseId: c.entreprise_id ?? null, clientId: c.client_id ?? null, type, texte, fichiers: images, chose: { id: c.id } }))}
			onmodifierFiche={(v) => maj({ note: v })}
			onmodifierNote={(n, v) => agir(() => modifierSuivi(n, { texte: v }))}
			onsupprimerNote={(n) => agir(() => modifierSuivi(n, { deleted_at: new Date().toISOString() }))}
		/>
	</div>

	<div class="bloc">
		<span class="titre">Fichiers</span>
		{#each fichiers as f (f.id)}
			{#if renomme === f.id}
				<form class="renommer" onsubmit={(e) => (e.preventDefault(), renommer(f))}>
					<label for="nom-{f.id}" class="visuellement-cache">Nom du fichier</label>
					<input id="nom-{f.id}" bind:value={nomFichier} />
					<button class="bouton petit" type="submit">OK</button>
					<button class="lien" type="button" onclick={() => (renomme = null)}>Annuler</button>
				</form>
			{:else}
				<span class="ligne-fichier">
					<button type="button" class="fichier" title={f.nom} onclick={() => agir(() => ouvrirFichier(f))}>{f.nom}</button>
					<button type="button" class="icone" aria-label="Renommer {f.nom}" title="Renommer" onclick={() => ((renomme = f.id), (nomFichier = f.nom))}>{@render crayon()}</button>
				</span>
			{/if}
		{/each}
		<label class="deposer">
			<input type="file" multiple onchange={deposer} disabled={envoi} />
			{envoi ? 'Envoi…' : 'Déposer un fichier'}
		</label>
	</div>

	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	{#if agenda.erreur}<p class="message erreur" role="alert">{agenda.erreur}</p>{/if}

	<button class="bouton" onclick={enregistrer}>Enregistrer</button>
</section>

{#if tempsEdite}
	<TempsFormulaire
		espaceId={tempsEdite.espace_id}
		temps={tempsEdite}
		etiquettesDuTemps={(tempsEdite.temps_etiquettes ?? []).map((/** @type {any} */ e) => e.etiquette_id)}
		fermer={(change) => {
			tempsEdite = null;
			if (change) rechargement++;
		}}
	/>
{/if}

<style>
	.boutons-temps {
		display: flex;
		flex-wrap: wrap;
		align-items: flex-start;
		gap: 0.5rem;
		width: 100%;
	}
	.boutons-temps :global(form) {
		flex: 1 1 100%;
	}
	.valeur {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.3rem;
	}
	.petit {
		padding: 0.4rem 0.8rem;
		font-size: 0.9rem;
	}
	.temps-liste {
		list-style: none;
		margin: 0;
		padding: 0;
		width: 100%;
		display: flex;
		flex-direction: column;
		gap: 0.5rem;
	}
	.temps-ligne {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		padding-bottom: 0.5rem;
		border-bottom: 1px solid var(--bord);
	}
	.temps-ligne .quand {
		flex: 1;
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.agenda {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		margin-top: 0.6rem;
		cursor: pointer;
	}
	.panneau {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.1rem 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 0.9rem;
	}
	.tete {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}
	.titre-champ {
		flex: 1;
		min-width: 0;
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.2rem;
		color: var(--petrole);
		border-color: transparent;
		background: transparent;
		padding-left: 0.25rem;
	}
	.titre-champ:hover,
	.titre-champ:focus {
		border-color: var(--bord);
	}
	.fermer {
		flex: none;
		font-size: 1.5rem;
		line-height: 1;
		background: none;
		border: 0;
		color: var(--petrole);
		cursor: pointer;
	}
	.sous {
		margin: -0.6rem 0 0 0.25rem;
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.vers-fiche {
		color: inherit;
		text-decoration: underline;
		text-underline-offset: 2px;
	}
	.bloc {
		display: flex;
		flex-direction: column;
		gap: 0.45rem;
		align-items: flex-start;
	}
	.bloc input[type='date'] {
		width: 100%;
		box-sizing: border-box;
	}
	.titre {
		font-weight: 600;
		font-size: 0.9rem;
		margin: 0;
	}
	.ligne-fichier {
		display: flex;
		align-items: center;
		gap: 0.3rem;
		max-width: 100%;
		min-width: 0;
	}
	.fichier {
		min-width: 0;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
		font: inherit;
		background: none;
		border: 0;
		padding: 0;
		color: var(--petrole);
		text-decoration: underline;
		cursor: pointer;
		text-align: left;
	}
	.icone {
		flex: none;
		width: 1.9rem;
		height: 1.9rem;
		display: inline-grid;
		place-items: center;
		border: 0;
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.renommer {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		align-items: center;
		width: 100%;
	}
	.renommer input {
		flex: 1 1 10rem;
		width: auto;
		min-width: 0;
	}
	.deposer {
		display: inline-flex;
		padding: 0.45rem 0.8rem;
		border: 1px dashed var(--bord);
		border-radius: var(--rayon-champ);
		font-weight: 600;
		font-size: 0.9rem;
		cursor: pointer;
		margin: 0;
	}
	.deposer input {
		position: absolute;
		width: 1px;
		height: 1px;
		opacity: 0;
	}
</style>
