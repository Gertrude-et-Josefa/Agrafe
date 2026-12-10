<script>
	import { page } from '$app/state';
	import { messageErreur } from '#lib/erreurs.js';
	import LigneTache from '#lib/LigneTache.svelte';
	import PanneauTache from '#lib/PanneauTache.svelte';
	import Catalogue from './Catalogue.svelte';
	import { versChampJour } from '#lib/duree.js';
	import { taches, estFaite, statutsActifs, creerStatut, modifierTache } from '#lib/taches.svelte.js';

	/** @type {'agenda' | 'catalogue' | 'statuts'} */
	let onglet = $state(/** @type {any} */ (page.url.searchParams.get('onglet')) ?? 'agenda');
	let erreur = $state('');
	/** @type {string | null} */
	let ouverte = $state(null);
	// Ouverture demandée ailleurs (fin de chrono, « est faite ? » : oui)
	$effect(() => {
		const o = taches.aOuvrir;
		if (!o?.tache) return;
		taches.aOuvrir = null;
		onglet = 'agenda';
		ouverte = o.tache;
	});
	let nouveauStatut = $state('');
	let nouvelleTache = $state(0);
	/** @type {string | null} */
	let renommage = $state(null);
	let nomRenomme = $state('');

	const tache = $derived(taches.liste.find((t) => t.id === ouverte) ?? null);

	/** Lundi de la semaine d'une date @param {Date} d */
	const lundi = (d) => {
		const x = new Date(d.getFullYear(), d.getMonth(), d.getDate());
		x.setDate(x.getDate() - ((x.getDay() + 6) % 7));
		return x;
	};

	// Agenda : en retard, puis semaine par semaine sur 8 semaines, puis sans échéance
	const semaines = $derived.by(() => {
		const auj = versChampJour(new Date());
		const ouvertes = taches.liste.filter((t) => !estFaite(t)).sort((a, b) => (a.echeance ?? '9').localeCompare(b.echeance ?? '9'));
		/** @type {{ titre: string, liste: any[] }[]} */
		const groupes = [];
		const retard = ouvertes.filter((t) => t.echeance && t.echeance < auj);
		if (retard.length) groupes.push({ titre: 'En retard', liste: retard });
		const debut = lundi(new Date());
		for (let i = 0; i < 8; i++) {
			const a = new Date(debut);
			a.setDate(a.getDate() + 7 * i);
			const b = new Date(a);
			b.setDate(b.getDate() + 7);
			const du = versChampJour(a);
			const au = versChampJour(b);
			const liste = ouvertes.filter((t) => t.echeance && t.echeance >= (i === 0 ? auj : du) && t.echeance < au);
			if (liste.length)
				groupes.push({ titre: i === 0 ? 'Cette semaine' : i === 1 ? 'Semaine prochaine' : `Semaine du ${a.toLocaleDateString('fr-FR', { day: 'numeric', month: 'long' })}`, liste });
		}
		const sans = ouvertes.filter((t) => !t.echeance);
		if (sans.length) groupes.push({ titre: 'Sans échéance', liste: sans });
		// Faites : les plus récentes d'abord
		const faites = taches.liste.filter((t) => estFaite(t)).sort((a, b) => (b.fait_le ?? b.echeance ?? '').localeCompare(a.fait_le ?? a.echeance ?? ''));
		if (faites.length) groupes.push({ titre: 'Faites', liste: faites });
		return groupes;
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
</script>

<div class="haut">
	<h1>Tâches</h1>
	{#if onglet === 'catalogue'}<button class="bouton" onclick={() => nouvelleTache++}>+ Nouvelle tâche</button>{/if}
</div>

<div class="onglets" role="tablist" aria-label="Tâches">
	<button role="tab" aria-selected={onglet === 'agenda'} onclick={() => (onglet = 'agenda')}>Agenda</button>
	<button role="tab" aria-selected={onglet === 'catalogue'} onclick={() => (onglet = 'catalogue')}>Catalogue</button>
	<button role="tab" aria-selected={onglet === 'statuts'} onclick={() => (onglet = 'statuts')}>Statuts</button>
</div>

{#if !taches.pret}
	<p class="doux">Chargement…</p>
{:else if !taches.disponible}
	<p class="message erreur">Tâches : la base n'est pas encore à jour (migration 11 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if onglet === 'agenda'}
		<div class="disposition">
			<div class="colonne">
				{#each semaines as g (g.titre)}
					<section class="carte">
						<h2>{g.titre}</h2>
						<ul class="liste">
							{#each g.liste as t (t.id)}
								<LigneTache {t} onouvrir={(x) => (ouverte = x.id)} onerreur={(m) => (erreur = m)} />
							{/each}
						</ul>
					</section>
				{:else}
					<p class="doux">Aucune tâche.</p>
				{/each}
			</div>
			{#if tache}
				<div class="cote"><PanneauTache t={tache} onfermer={() => (ouverte = null)} /></div>
			{/if}
		</div>
	{:else if onglet === 'catalogue'}
		<Catalogue nouveau={nouvelleTache} />
	{:else}
		<section class="carte etroite">
			<ul class="liste">
				{#each statutsActifs() as s (s.id)}
					<li class="statut">
						{#if renommage === s.id}
							<form class="saisie" onsubmit={(e) => (e.preventDefault(), nomRenomme.trim() && agir(async () => { await modifierTache('statuts_taches', s.id, { nom: nomRenomme.trim() }); renommage = null; }))}>
								<label for="ren-st" class="visuellement-cache">Nom du statut</label>
								<input id="ren-st" bind:value={nomRenomme} />
								<button class="bouton" type="submit">OK</button>
								<button class="lien" type="button" onclick={() => (renommage = null)}>Annuler</button>
							</form>
						{:else}
							<span>{s.nom}</span>
							<button class="lien" onclick={() => ((renommage = s.id), (nomRenomme = s.nom))}>Renommer</button>
							{#if !s.cle}
								<button class="lien" onclick={() => agir(() => modifierTache('statuts_taches', s.id, { archived_at: new Date().toISOString() }))}>Archiver</button>
							{/if}
						{/if}
					</li>
				{/each}
			</ul>
			<form class="saisie" onsubmit={(e) => (e.preventDefault(), nouveauStatut.trim() && agir(async () => { await creerStatut(nouveauStatut); nouveauStatut = ''; }))}>
				<label for="nv-st" class="visuellement-cache">Nouveau statut</label>
				<input id="nv-st" bind:value={nouveauStatut} placeholder="Nouveau statut" />
				<button class="bouton secondaire" type="submit" disabled={!nouveauStatut.trim()}>Ajouter</button>
			</form>
		</section>
	{/if}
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
	}
	.onglets {
		display: flex;
		gap: 0.1rem;
		margin: 1rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.onglets button {
		font: inherit;
		background: none;
		border: 0;
		border-bottom: 3px solid transparent;
		margin-bottom: -1px;
		padding: 0.6rem 0.9rem;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.onglets button[aria-selected='true'] {
		color: var(--encre);
		font-weight: 600;
		border-bottom-color: var(--citron);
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
	.cote {
		flex: 1 1 340px;
		max-width: 440px;
		position: sticky;
		top: 1rem;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	.carte.etroite {
		max-width: 520px;
	}
	h2 {
		margin: 0 0 0.25rem;
		font-size: 1.05rem;
	}
	.liste {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.statut {
		display: flex;
		align-items: center;
		gap: 1rem;
		padding: 0.55rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.statut span {
		flex: 1;
	}
	.saisie {
		display: flex;
		gap: 0.5rem;
		align-items: center;
		margin-top: 0.75rem;
		flex-wrap: wrap;
	}
	.saisie input {
		flex: 1 1 10rem;
		width: auto;
	}
	.doux {
		color: var(--texte-doux);
	}
	@media (max-width: 800px) {
		.cote {
			position: static;
			max-width: none;
			order: -1;
		}
	}
</style>
