<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { nomEntreprise } from '#lib/referentiel.svelte.js';
	import { hms, secondes } from '#lib/duree.js';
	import StatutTemps from '#lib/StatutTemps.svelte';
	import TempsFormulaire from '#lib/TempsFormulaire.svelte';
	import { chrono } from '#lib/chrono.svelte.js';
	import { acces, chargerAcces, accesDeTache, ouvrirAcces, typeDe } from '#lib/acces.svelte.js';
	import { suivi, chargerParTache, cocher, modifierSuivi, deposer as deposerSuivi } from '#lib/suivi.svelte.js';
	import AjoutLien from '#lib/AjoutLien.svelte';
	import LiensAffiches from '#lib/LiensAffiches.svelte';
	import { chargerLiens, liensDeLaTache, ajouterLien, retirerLien } from '#lib/liens.svelte.js';
	import { ref } from '#lib/referentiel.svelte.js';
	import {
		libelleTache,
		statutsActifs,
		statutCle,
		ficheCatalogue,
		forfait,
		estFaite,
		changerStatut,
		chronoSurTache,
		fichiersDe,
		deposerJustificatif,
		supprimerJustificatif,
		taches,
		echeanceModifiable,
		changerEcheance,
		ouvrirFichier,
		modifierTache,
		pointsDeTache,
		estControle,
		cocherControle
	} from '#lib/taches.svelte.js';

	/**
	 * Le détail d'une tâche : statut, justificatif, temps et facturation.
	 * @type {{ t: any, onfermer: () => void }}
	 */
	let { t, onfermer } = $props();

	let erreur = $state('');
	let envoi = $state(false);
	/** @type {any[]} temps rattachés à la tâche */
	let temps = $state([]);

	const cat = $derived(ficheCatalogue(t.catalogue_id));
	const duree = $derived(forfait(t));
	const fichiers = $derived(fichiersDe(t.id));
	$effect(() => {
		taches.espaceId;
		chargerAcces();
	});
	const accesTache = $derived(acces.disponible ? accesDeTache(t) : []);
	/** @type {string | null} */
	let accesCopie = $state(null);
	/** @param {any} a */
	function ouvrirSite(a) {
		if (ouvrirAcces(a)) {
			accesCopie = a.id;
			setTimeout(() => accesCopie === a.id && (accesCopie = null), 2500);
		}
	}
	let echeanceEditee = $state(false);
	let complementEdite = $state(false);
	let nouveauComplement = $state('');
	let nouvelleEcheance = $state('');
	const echeance = $derived(t.echeance ? new Date(`${t.echeance}T00:00:00`).toLocaleDateString('fr-FR') : '');

	$effect(() => {
		const id = t.id;
		void t.temps_id;
		void rechargement;
		void chrono.version;
		supabase
			.from('temps')
			.select('*, temps_etiquettes(etiquette_id)')
			.eq('tache_id', id)
			.is('deleted_at', null)
			.order('debut')
			.then(({ data }) => (temps = data ?? []));
	});
	$effect(() => {
		chargerParTache(t.id);
		chargerLiens('tache_id', [t.id]);
	});
	let ajoutLien = $state(false);
	/** @type {HTMLElement | undefined} */
	let zone = $state();
	// Sur téléphone, le panneau s'affiche en haut : on le montre
	$effect(() => {
		void t.id;
		if (zone && window.innerWidth < 800) zone.scrollIntoView({ behavior: 'smooth', block: 'start' });
	});
	let rechargement = $state(0);
	/** @type {any | null} temps ouvert dans le formulaire */
	let tempsEdite = $state(null);
	/** @param {any} x */
	async function supprimerTemps(x) {
		if (!(await confirmer('Mettre ce temps à la corbeille ?'))) return;
		agir(async () => {
			const { error } = await supabase.from('temps').update({ deleted_at: new Date().toISOString() }).eq('id', x.id);
			if (error) throw error;
			rechargement++;
		});
	}
	/** @param {any} x */
	const quandTemps = (x) => {
		const d = new Date(x.debut);
		const h = (/** @type {Date} */ v) => v.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
		return `${d.toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' })} · ${h(d)}${x.fin ? `-${h(new Date(x.fin))}` : ''}`;
	};
	// Renommer un justificatif
	/** @type {string | null} */
	let fichierRenomme = $state(null);
	let nomFichier = $state('');
	/** @param {any} f */
	function renommer(f) {
		const nom = nomFichier.trim();
		if (!nom) return;
		agir(async () => {
			const { error } = await supabase.from('fichiers').update({ nom }).eq('id', f.id);
			if (error) throw error;
			f.nom = nom;
			fichierRenomme = null;
		});
	}
	const liensTache = $derived(liensDeLaTache(t.id));
	const aCocher = $derived((suivi.parTache[t.id] ?? []).filter((n) => n.a_cocher));
	const notesSuivi = $derived((suivi.parTache[t.id] ?? []).filter((n) => !n.a_cocher && n.texte));
	const clientId = $derived(t.client_id ?? ref.entreprises.find((e) => e.id === t.entreprise_id)?.client_id ?? null);
	const total = $derived(temps.reduce((s, x) => s + (x.fin ? secondes(x.debut, x.fin) : 0), 0) / 60);

	// ------------------------------------------------ notes de la tâche
	/** @type {string | null} 'tache' (note de la fiche) ou id d'une note du suivi */
	let enEdition = $state(null);
	let texteEdition = $state('');
	let nouvelleNote = $state('');
	/** @type {'note' | 'message'} */
	let typeNote = $state('note');
	let envoiNote = $state(false);
	const cleBrouillon = $derived(`agrafe-brouillon-tache-${t.id}`);
	// brouillon conservé si on ferme le panneau avant de déposer
	$effect(() => {
		const cle = cleBrouillon;
		try {
			nouvelleNote = localStorage.getItem(cle) ?? '';
		} catch {
			nouvelleNote = '';
		}
		enEdition = null;
	});
	/** @param {string} v */
	function saisirNote(v) {
		nouvelleNote = v;
		try {
			if (v.trim()) localStorage.setItem(cleBrouillon, v);
			else localStorage.removeItem(cleBrouillon);
		} catch {
			/* stockage indisponible */
		}
	}
	async function deposerNote() {
		const texte = nouvelleNote.trim();
		if (!texte || envoiNote) return;
		envoiNote = true;
		await agir(async () => {
			if (t.entreprise_id) await deposerSuivi({ entrepriseId: t.entreprise_id, type: typeNote, texte, tache: { id: t.id } });
			else await modifierTache('taches', t.id, { note: [t.note, texte].filter(Boolean).join('\n') });
			saisirNote('');
		});
		envoiNote = false;
	}
	/** @param {string} cle @param {string} texte */
	function editer(cle, texte) {
		enEdition = cle;
		texteEdition = texte;
	}
	/** @param {any} n note du suivi, ou null pour la note de la fiche */
	async function validerEdition(n) {
		const v = texteEdition.trim();
		await agir(() => (n ? modifierSuivi(n, { texte: v }) : modifierTache('taches', t.id, { note: v || null })));
		enEdition = null;
	}
	/** @param {any} n */
	async function supprimerNote(n) {
		if (!(await confirmer('Supprimer cette note ?'))) return;
		agir(() => (n ? modifierSuivi(n, { deleted_at: new Date().toISOString() }) : modifierTache('taches', t.id, { note: null })));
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

	/** @param {Event} e */
	function deposer(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const f = input.files?.[0];
		if (!f) return;
		envoi = true;
		agir(async () => {
			await deposerJustificatif(t, f);
			input.value = '';
		}).finally(() => (envoi = false));
	}

	/** @param {any} x @param {Record<string, boolean>} champs */
	function majTemps(x, champs) {
		agir(async () => {
			const { error } = await supabase.from('temps').update(champs).eq('id', x.id);
			if (error) throw error;
			Object.assign(x, champs);
		});
	}
</script>

<aside class="panneau" aria-label="Tâche" bind:this={zone}>
	<div class="tete">
		<div>
			{#if complementEdite}
				<form class="complement-edition" onsubmit={(ev) => (ev.preventDefault(), agir(async () => { await modifierTache('taches', t.id, { complement: nouveauComplement.trim() || null }); complementEdite = false; }))}>
					<span class="titre-fixe">{libelleTache(t)}</span>
					<label for="cpl-{t.id}" class="visuellement-cache">Complément du nom</label>
					<!-- svelte-ignore a11y_autofocus -->
					<input id="cpl-{t.id}" bind:value={nouveauComplement} autofocus onkeydown={(ev) => ev.key === 'Escape' && (complementEdite = false)} />
					<button type="submit" class="bouton petit">OK</button>
					<button type="button" class="lien" onclick={() => (complementEdite = false)}>Annuler</button>
				</form>
			{:else}
				<h2>
					{libelleTache(t)}{#if t.complement}<small class="complement">{t.complement}</small>{/if}
					<button type="button" class="icone crayon-titre" aria-label="Compléter le nom" title="Compléter le nom" onclick={() => ((complementEdite = true), (nouveauComplement = t.complement ?? ''))}>{@render crayon()}</button>
				</h2>
			{/if}
			<p class="sous">
				{#if t.entreprise_id && clientId}<a class="vers-fiche" href="/clients/{clientId}?onglet={t.entreprise_id}">{nomEntreprise(t.entreprise_id)}</a>{:else}{nomEntreprise(t.entreprise_id)}{/if}{#if echeance || echeanceModifiable(t)}{t.entreprise_id ? ' · ' : ''}{#if echeanceEditee}<span class="echeance-edition"><label for="ech-{t.id}" class="visuellement-cache">Échéance</label><input id="ech-{t.id}" type="date" bind:value={nouvelleEcheance} /><button type="button" class="bouton petit" disabled={!nouvelleEcheance} onclick={() => agir(async () => { await changerEcheance(t, nouvelleEcheance); echeanceEditee = false; })}>OK</button><button type="button" class="lien" onclick={() => (echeanceEditee = false)}>Annuler</button></span>{:else if echeanceModifiable(t)}<button type="button" class="lien echeance-lien" title="Changer l'échéance" onclick={() => ((echeanceEditee = true), (nouvelleEcheance = t.echeance ?? ''))}>{echeance ? `échéance ${echeance}` : 'échéance'}</button>{:else}échéance {echeance}{/if}{/if}
			</p>
			{#if accesTache.length}
				<div class="acces">
					{#each accesTache as a (a.id)}
						<button type="button" class="bouton-acces" title={a.identifiant ? `Copie ${a.identifiant} et ouvre le site` : 'Ouvre le site'} onclick={() => ouvrirSite(a)}>
							<svg viewBox="0 0 24 24" width="15" height="15" aria-hidden="true"><path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" /></svg>
							{accesCopie === a.id ? 'Identifiant copié' : typeDe(a)}
						</button>
					{/each}
				</div>
			{/if}
		</div>
		<button type="button" class="fermer" aria-label="Fermer" onclick={onfermer}>×</button>
	</div>


	<div class="bloc">
		<span class="titre">Statut</span>
		<div class="pastilles">
			{#each statutsActifs() as s (s.id)}
				<button type="button" class:on={t.statut_id === s.id && !t.demande_client} aria-pressed={t.statut_id === s.id} onclick={() => agir(() => changerStatut(t, s.id))}>{s.nom}</button>
			{/each}
		</div>
	</div>

	{#if pointsDeTache(t).length}
		<div class="bloc">
			<span class="titre">Vérification · {pointsDeTache(t).filter((p) => estControle(t.id, p.id)).length}/{pointsDeTache(t).length}</span>
			<ul class="cases">
				{#each pointsDeTache(t) as p (p.id)}
					<li>
						<input type="checkbox" id="ctl-{p.id}" aria-label={p.libelle} checked={estControle(t.id, p.id)} onchange={(ev) => agir(() => cocherControle(t, p, /** @type {HTMLInputElement} */ (ev.currentTarget).checked))} />
						<span>{p.libelle}</span>
					</li>
				{/each}
			</ul>
		</div>
	{/if}

	{#if aCocher.length}
		<div class="bloc">
			<span class="titre">À cocher</span>
			<ul class="cases">
				{#each aCocher as n (n.id)}
					<li>
						<input type="checkbox" checked={n.coche} aria-label="Fait : {n.texte}" onchange={(ev) => agir(() => cocher(n, /** @type {HTMLInputElement} */ (ev.currentTarget).checked))} />
						<span>{n.texte} <small>· {new Date(`${n.date_suivi}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' })}</small></span>
					</li>
				{/each}
			</ul>
		</div>
	{/if}

	{#if true}
		<div class="bloc">
			<span class="titre">Justificatif</span>
			{#each fichiers as f (f.id)}
				{#if fichierRenomme === f.id}
					<form class="renommer" onsubmit={(e) => (e.preventDefault(), renommer(f))}>
						<label for="nom-{f.id}" class="visuellement-cache">Nom du fichier</label>
						<input id="nom-{f.id}" bind:value={nomFichier} />
						<button class="bouton petit" type="submit">OK</button>
						<button class="lien" type="button" onclick={() => (fichierRenomme = null)}>Annuler</button>
					</form>
				{:else}
					<span class="ligne-fichier">
						<button type="button" class="fichier" title={f.nom} onclick={() => agir(() => ouvrirFichier(f))}>{f.nom}</button>
						<button type="button" class="icone" aria-label="Renommer {f.nom}" title="Renommer" onclick={() => ((fichierRenomme = f.id), (nomFichier = f.nom))}>{@render crayon()}</button>
						<button type="button" class="icone" aria-label="Supprimer {f.nom}" title="Supprimer" onclick={async () => (await confirmer(`Supprimer « ${f.nom} » ?`)) && agir(() => supprimerJustificatif(f))}>
							<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
						</button>
					</span>
				{/if}
			{/each}
			<label class="deposer" class:attention={t.provisoire}>
				<input type="file" onchange={deposer} disabled={envoi} />
				{envoi ? 'Envoi…' : 'Déposer le fichier'}
			</label>
		</div>
	{/if}

	<div class="bloc">
		<span class="titre">Temps</span>
		{#if duree}
			<p class="valeur">{hms(duree * 60)} <span class="sous">forfait</span></p>
		{:else}
			<p class="valeur">{hms(Math.round(total * 60))}</p>
			{#if !estFaite(t)}
				<button type="button" class="bouton secondaire petit" onclick={() => agir(() => chronoSurTache(t))}>▶ Lancer le chrono</button>
			{/if}
		{/if}
		{#if temps.length}
			<ul class="temps-liste">
				{#each temps as x (x.id)}
					<li>
						<span class="temps-ligne">
							<span class="quand">{quandTemps(x)}</span>
							<strong>{x.fin ? hms(secondes(x.debut, x.fin)) : 'en cours'}</strong>
							<button type="button" class="icone" aria-label="Modifier ce temps" title="Modifier" onclick={() => (tempsEdite = x)}>{@render crayon()}</button>
							<button type="button" class="icone" aria-label="Supprimer ce temps" title="Supprimer" onclick={() => supprimerTemps(x)}>
								<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
							</button>
						</span>
						<StatutTemps t={x} onchange={(c) => majTemps(x, c)} />
					</li>
				{/each}
			</ul>
		{/if}
	</div>

	<div class="bloc">
		<label for="note-tache" class="titre">Note</label>
		{#if t.note || notesSuivi.length}
			<ul class="notes-suivi">
				{#each [...(t.note ? [{ cle: 'tache', n: null, texte: t.note, date: '' }] : []), ...notesSuivi.map((n) => ({ cle: n.id, n, texte: n.texte, date: n.date_suivi }))] as item (item.cle)}
					<li>
						{#if enEdition === item.cle}
							<form class="edition-note" onsubmit={(ev) => (ev.preventDefault(), validerEdition(item.n))}>
								<label for="ed-{item.cle}" class="visuellement-cache">Texte de la note</label>
								<!-- svelte-ignore a11y_autofocus -->
								<textarea id="ed-{item.cle}" rows="4" bind:value={texteEdition} autofocus onkeydown={(ev) => ev.key === 'Escape' && (enEdition = null)}></textarea>
								<div class="edition-boutons">
									<button type="button" class="lien" onclick={() => (enEdition = null)}>Annuler</button>
									<button type="submit" class="bouton" disabled={!!item.n && !texteEdition.trim()}>Enregistrer</button>
								</div>
							</form>
						{:else}
							<span class="texte-note">{item.texte}{#if item.date} <small>· {new Date(`${item.date}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' })}</small>{/if}</span>
							<span class="actions-note">
								<button type="button" class="icone" aria-label="Modifier la note" title="Modifier" onclick={() => editer(item.cle, item.texte)}>
									<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM13.5 6.5l4 4" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
								</button>
								<button type="button" class="icone" aria-label="Supprimer la note" title="Supprimer" onclick={() => supprimerNote(item.n)}>
									<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
								</button>
							</span>
						{/if}
					</li>
				{/each}
			</ul>
		{/if}
		{#if t.entreprise_id}
			<div class="type-note" role="tablist" aria-label="Type">
				<button type="button" role="tab" aria-selected={typeNote === 'note'} onclick={() => (typeNote = 'note')}>Note privée</button>
				<button type="button" role="tab" aria-selected={typeNote === 'message'} onclick={() => (typeNote = 'message')}>Message au client</button>
			</div>
		{/if}
		<form class="nouvelle-note" onsubmit={(ev) => (ev.preventDefault(), deposerNote())}>
			<textarea id="note-tache" rows="3" value={nouvelleNote} oninput={(ev) => saisirNote(ev.currentTarget.value)} onkeydown={(ev) => ev.key === 'Enter' && (ev.metaKey || ev.ctrlKey) && (ev.preventDefault(), deposerNote())}></textarea>
			<button type="submit" class="bouton" disabled={envoiNote || !nouvelleNote.trim()}>Déposer</button>
		</form>
	</div>

	<div class="bloc">
		<span class="titre">Fichiers liés</span>
		{#if liensTache.length}
			<div><LiensAffiches liste={liensTache} onretirer={async (l) => (await confirmer(`Retirer le lien « ${l.nom} » ?`)) && agir(() => retirerLien(l))} /></div>
		{/if}
		{#if ajoutLien}
			<AjoutLien
				onajout={async (l) => {
					for (const x of l) await ajouterLien(t.espace_id, { ...x, tache_id: t.id });
					ajoutLien = false;
				}}
				onannuler={() => (ajoutLien = false)}
			/>
		{:else}
			<button type="button" class="lien ajout-lien" onclick={() => (ajoutLien = true)}>+ Fichier Drive ou en ligne</button>
		{/if}
	</div>


	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if !estFaite(t)}
		<button type="button" class="bouton" onclick={() => { const s = statutCle('faite'); if (s) agir(() => changerStatut(t, s.id)); }}>✓ Marquer comme faite</button>
	{/if}
</aside>

{#snippet crayon()}
	<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 19h4L19.5 8.5a2.1 2.1 0 0 0-3-3L6 16v3zM14.5 7.5l3 3" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
{/snippet}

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
	.ligne-fichier {
		display: flex;
		align-items: center;
		gap: 0.3rem;
		max-width: 100%;
		min-width: 0;
	}
	.ligne-fichier .fichier {
		min-width: 0;
		overflow: hidden;
		text-overflow: ellipsis;
		white-space: nowrap;
		text-align: left;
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
	.icone {
		flex: none;
		width: 1.9rem;
		height: 1.9rem;
		display: inline-grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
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
	.temps-liste li {
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
		padding-bottom: 0.5rem;
		border-bottom: 1px solid var(--bord);
	}
	.temps-ligne {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}
	.temps-ligne .quand {
		flex: 1;
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.vers-fiche {
		color: inherit;
		text-decoration: underline;
		text-underline-offset: 2px;
	}
	.cases {
		list-style: none;
		margin: 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.cases li {
		display: flex;
		gap: 0.6rem;
		align-items: flex-start;
	}
	.cases input {
		width: 1.1rem;
		height: 1.1rem;
		flex: none;
		margin-top: 0.15rem;
	}
	.cases small {
		color: var(--texte-doux);
	}
	.ajout-lien {
		align-self: flex-start;
		font-size: 0.9rem;
	}
	.panneau {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 1rem;
		box-shadow: -8px 0 26px rgb(3 45 50 / 0.08);
	}
	.tete {
		display: flex;
		justify-content: space-between;
		gap: 0.5rem;
	}
	h2 {
		margin: 0;
		font-size: 1.3rem;
	}
	.sous {
		margin: 0.2rem 0 0;
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.fermer {
		font: inherit;
		font-size: 1.5rem;
		line-height: 1;
		width: 2.2rem;
		height: 2.2rem;
		border: 0;
		background: none;
		color: var(--petrole);
		cursor: pointer;
	}
	.bloc {
		display: flex;
		flex-direction: column;
		gap: 0.45rem;
		align-items: flex-start;
	}
	.titre {
		font-weight: 600;
		font-size: 0.9rem;
		margin: 0;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
	}
	.pastilles button {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.8rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.pastilles button.on {
		background: var(--accent-clair);
		border-color: var(--citron);
		font-weight: 600;
	}
	.fichier {
		font: inherit;
		background: none;
		border: 0;
		padding: 0;
		color: var(--petrole);
		text-decoration: underline;
		cursor: pointer;
	}
	.deposer {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		margin: 0;
		font-weight: 500;
		padding: 0.45rem 0.85rem;
		border: 1px dashed var(--bord);
		border-radius: var(--rayon-champ);
		cursor: pointer;
	}
	.deposer.attention {
		border-color: var(--corail);
	}
	.deposer input {
		position: absolute;
		width: 1px;
		height: 1px;
		opacity: 0;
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
	textarea {
		width: 100%;
	}
	.notes-suivi {
		list-style: none;
		margin: 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
	}
	.notes-suivi li {
		display: flex;
		align-items: flex-start;
		gap: 0.4rem;
		padding: 0.4rem 0.4rem 0.4rem 0.6rem;
		border-radius: var(--rayon-champ);
		background: var(--gris-bleute);
	}
	.texte-note {
		flex: 1;
		min-width: 0;
		white-space: pre-line;
		overflow-wrap: anywhere;
	}
	.actions-note {
		flex: none;
		display: flex;
		gap: 0.1rem;
	}
	.actions-note .icone {
		border: none;
		background: none;
		padding: 0.2rem;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.actions-note .icone:hover {
		color: var(--petrole);
	}
	.edition-note {
		flex: 1;
		align-self: stretch;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.edition-note textarea,
	.nouvelle-note textarea {
		width: 100%;
		align-self: stretch;
	}
	.texte-note small {
		margin-left: 0.25rem;
	}
	.edition-boutons {
		display: flex;
		justify-content: flex-end;
		align-items: center;
		gap: 0.75rem;
	}
	.type-note {
		display: inline-flex;
		gap: 0.25rem;
		padding: 0.2rem;
		border-radius: 999px;
		background: var(--gris-bleute);
	}
	.type-note button {
		font: inherit;
		font-size: 0.85rem;
		border: 0;
		border-radius: 999px;
		padding: 0.3rem 0.8rem;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.type-note button[aria-selected='true'] {
		background: var(--carte);
		color: var(--petrole);
		font-weight: 600;
		box-shadow: 0 1px 3px rgb(3 45 50 / 0.12);
	}
	.nouvelle-note {
		align-self: stretch;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.nouvelle-note .bouton {
		align-self: flex-end;
	}
	.notes-suivi small {
		color: var(--texte-doux);
	}
	.acces {
		display: flex;
		flex-wrap: wrap;
		gap: 0.35rem;
		margin-top: 0.5rem;
	}
	.bouton-acces {
		display: inline-flex;
		align-items: center;
		gap: 0.35rem;
		font: inherit;
		font-size: 0.82rem;
		font-weight: 600;
		padding: 0.25rem 0.7rem;
		border-radius: 999px;
		border: 0;
		background: var(--petrole);
		color: #fff;
		cursor: pointer;
	}
	.bouton-acces:hover {
		background: color-mix(in srgb, var(--petrole) 85%, var(--citron));
	}
	.complement {
		margin-left: 0.4rem;
		font-family: var(--police-texte, inherit);
		font-size: 0.8rem;
		font-weight: 500;
		color: var(--texte-doux);
	}
	.crayon-titre {
		vertical-align: middle;
		margin-left: 0.2rem;
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
		padding: 0.1rem;
	}
	.complement-edition {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem;
	}
	.complement-edition .titre-fixe {
		font-family: var(--police-titre);
		font-weight: 700;
		font-size: 1.1rem;
		color: var(--petrole);
	}
	.complement-edition input {
		flex: 1 1 10rem;
		width: auto;
		padding: 0.35rem 0.6rem;
	}
	.echeance-lien {
		font: inherit;
		color: inherit;
	}
	.echeance-edition {
		display: inline-flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem;
		margin-top: 0.3rem;
	}
</style>
