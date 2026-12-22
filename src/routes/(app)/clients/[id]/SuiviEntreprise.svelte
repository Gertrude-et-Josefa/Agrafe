<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import Composeur from '#lib/Composeur.svelte';
	import SaisieAvecTache from '#lib/SaisieAvecTache.svelte';
	import { ref } from '#lib/referentiel.svelte.js';
	import LiensAffiches from '#lib/LiensAffiches.svelte';
	import ImageSuivi, { estImage } from '#lib/ImageSuivi.svelte';
	import { liensDuSuivi, retirerLien } from '#lib/liens.svelte.js';
	import { taches, libelleTache, statutAffiche, creerTache } from '#lib/taches.svelte.js';
	import { suivi, chargerEntreprise, fichiersDuSuivi, auteur, modifierSuivi, cocher, ouvrirWhatsApp, ouvrirPieceJointe } from '#lib/suivi.svelte.js';

	/** @type {{ entrepriseId: string, onrelation?: (id: string) => void }} */
	let { entrepriseId, onrelation } = $props();

	const MOIS = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
	let erreur = $state('');
	let charge = $state(false);

	$effect(() => {
		const id = entrepriseId;
		charge = false;
		chargerEntreprise(id)
			.catch((e) => (erreur = messageErreur(e)))
			.finally(() => (charge = true));
	});

	const entrees = $derived(suivi.parEntreprise[entrepriseId] ?? []);

	// Regroupement par mois ; les notes reliées à une tâche forment une carte de tâche
	const mois = $derived.by(() => {
		/** @type {Map<string, { cle: string, titre: string, items: any[] }>} */
		const groupes = new Map();
		/** @type {Map<string, any>} */
		const cartes = new Map();
		for (const e of entrees) {
			const d = new Date(`${e.date_suivi}T00:00:00`);
			const cle = `${d.getFullYear()}-${String(d.getMonth()).padStart(2, '0')}`;
			if (!groupes.has(cle)) groupes.set(cle, { cle, titre: `${MOIS[d.getMonth()]} ${d.getFullYear()}`, items: [] });
			const g = /** @type {any} */ (groupes.get(cle));
			if (e.tache_id) {
				let carte = cartes.get(e.tache_id);
				if (!carte) {
					carte = { genre: 'tache', id: 'tache-' + e.tache_id, tache: taches.liste.find((t) => t.id === e.tache_id), notes: [] };
					cartes.set(e.tache_id, carte);
					g.items.push(carte);
				}
				carte.notes.push(e);
			} else g.items.push({ genre: 'entree', id: e.id, e });
		}
		return [...groupes.values()].sort((a, b) => b.cle.localeCompare(a.cle));
	});

	/** @param {any} e */
	const quand = (e) => {
		const d = new Date(`${e.date_suivi}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' });
		const h = new Date(e.created_at).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
		return `${d} · ${h}`;
	};
	const jourLong = (/** @type {string | null} */ d) => (d ? new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR') : '');

	/** @param {any} e */
	async function supprimer(e) {
		if (!(await confirmer(e.type === 'message' ? 'Supprimer ce message ?' : 'Supprimer cette note ?'))) return;
		agir(() => modifierSuivi(e, { deleted_at: new Date().toISOString() }));
	}

	// Modification d'une note déposée
	/** @type {string | null} */
	let enEdition = $state(null);
	let texteEdition = $state('');
	/** @type {{ id?: string, nouvelle?: string, libelle: string } | null} */
	let tacheEdition = $state(null);
	/** @param {any} e */
	function editer(e) {
		enEdition = e.id;
		texteEdition = e.texte ?? '';
		const t = e.tache_id ? taches.liste.find((x) => x.id === e.tache_id) : null;
		tacheEdition = e.tache_id ? { id: e.tache_id, libelle: t ? libelleTache(t) : 'Tâche' } : null;
	}
	/** @param {any} e */
	async function validerEdition(e) {
		const t = texteEdition.trim();
		if (!t) return;
		await agir(async () => {
			let tacheId = tacheEdition?.id ?? null;
			if (!tacheId && tacheEdition?.nouvelle) {
				const ent = ref.entreprises.find((x) => x.id === entrepriseId);
				tacheId = (await creerTache({ nom: tacheEdition.nouvelle, entreprise_id: entrepriseId, client_id: ent?.client_id ?? null })).id;
			}
			await modifierSuivi(e, tacheId === (e.tache_id ?? null) ? { texte: t } : { texte: t, tache_id: tacheId });
		});
		enEdition = null;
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
</script>

{#snippet poubelle(/** @type {any} */ e)}
	<button type="button" class="icone" aria-label={e.type === 'message' ? 'Supprimer le message' : 'Supprimer la note'} title="Supprimer" onclick={() => supprimer(e)}>
		<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
	</button>
{/snippet}

{#snippet stylo(/** @type {any} */ e)}
	<button type="button" class="icone" aria-label="Modifier la note" title="Modifier" onclick={() => editer(e)}>
		<svg viewBox="0 0 24 24" width="17" height="17" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM13.5 6.5l4 4" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
	</button>
{/snippet}

{#snippet edition(/** @type {any} */ e)}
	<form class="edition" onsubmit={(ev) => (ev.preventDefault(), validerEdition(e))}>
		<label for="ed-{e.id}" class="visuellement-cache">Texte de la note</label>
		<SaisieAvecTache id="ed-{e.id}" {entrepriseId} bind:valeur={texteEdition} bind:tache={tacheEdition} onechap={() => (enEdition = null)} />
		<div class="edition-boutons">
			<button type="button" class="lien" onclick={() => (enEdition = null)}>Annuler</button>
			<button type="submit" class="bouton" disabled={!texteEdition.trim()}>Enregistrer</button>
		</div>
	</form>
{/snippet}

{#snippet pj(/** @type {any} */ e)}
	<LiensAffiches liste={liensDuSuivi(e.id)} onretirer={async (l) => (await confirmer(`Retirer le lien « ${l.nom} » ?`)) && agir(() => retirerLien(l))} />
	{#each fichiersDuSuivi(e.id) as f (f.id)}
		{#if estImage(f)}
			<ImageSuivi {f} />
		{:else}
		<button type="button" class="pj" onclick={() => agir(() => ouvrirPieceJointe(f))}>
			<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M20 11.5l-8.2 8.2a5 5 0 0 1-7.1-7.1l8.5-8.5a3.3 3.3 0 0 1 4.7 4.7l-8.4 8.4a1.7 1.7 0 0 1-2.4-2.4l7.7-7.7" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" /></svg>
			{f.nom}
		</button>
		{/if}
	{/each}
{/snippet}

<section class="carte">
	<Composeur {entrepriseId} />
</section>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if !suivi.disponible}
	<p class="message erreur">Suivi : la base n'est pas encore à jour (migration 12 à passer dans Supabase).</p>
{:else if charge && !entrees.length}
	<p class="doux">Aucune note.</p>
{/if}

{#each mois as g (g.cle)}
	<section class="carte">
		<h2><span class="point" aria-hidden="true"></span>{g.titre}</h2>
		<ul class="fil">
			{#each g.items as it (it.id)}
				{#if it.genre === 'tache'}
					<li class="tache">
						<div class="tete">
							<strong>{it.tache ? libelleTache(it.tache) : 'Tâche'}{#if it.tache?.complement}<small class="complement">{it.tache.complement}</small>{/if}</strong>
							{#if it.tache}<span class="doux">{it.tache.echeance ? `Échéance ${jourLong(it.tache.echeance)} · ` : ''}{statutAffiche(it.tache).libelle.toLowerCase()}</span>{/if}
						</div>
						<ul class="cases">
							{#each it.notes as n (n.id)}
								<li class:sans-case={!n.a_cocher}>
									{#if enEdition === n.id}
										{@render edition(n)}
									{:else if n.a_cocher}
										<input type="checkbox" checked={n.coche} aria-label="Fait : {n.texte}" onchange={(ev) => agir(() => cocher(n, /** @type {HTMLInputElement} */ (ev.currentTarget).checked))} />
										<span class:barre={n.coche}>{n.texte}</span>
									{:else}
										<span class="texte-note">{n.texte}{#if n.type === 'message'} <small>· message</small>{/if} <small>· {quand(n)}</small>{@render pj(n)}</span>
									{/if}
									{#if enEdition !== n.id}
										{@render stylo(n)}
										{@render poubelle(n)}
									{/if}
								</li>
							{/each}
						</ul>
					</li>
				{:else if it.e.type === 'message'}
					<li class="message-fil" class:moi={it.e.cote === 'prestataire'}>
						<div class="bulle-ligne">
							{#if it.e.cote === 'prestataire'}
								{@render poubelle(it.e)}
								<button type="button" class="icone rond" aria-label="Transférer sur WhatsApp" title="Transférer sur WhatsApp" onclick={() => ouvrirWhatsApp(entrepriseId, it.e.texte)}>
									<svg viewBox="0 0 24 24" width="17" height="17" aria-hidden="true"><path d="M14 5l6 6-6 6M20 11H9a5 5 0 0 0-5 5v3" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
								</button>
							{/if}
							{#if it.e.texte}<span class="bulle">{it.e.texte}</span>{/if}
						</div>
						{@render pj(it.e)}
						<small>{it.e.cote === 'prestataire' ? 'Message au client' : auteur(it.e)} · {quand(it.e)}</small>
					</li>
				{:else if it.e.chose_id}
					<li class="note">
						<span class="date">{quand(it.e)}</span>
						<input type="checkbox" checked={it.e.coche} aria-label="Fait : {it.e.texte}" onchange={(ev) => agir(() => cocher(it.e, /** @type {HTMLInputElement} */ (ev.currentTarget).checked))} />
						<span class="texte" class:barre={it.e.coche}>{it.e.texte}</span>
						{@render poubelle(it.e)}
					</li>
				{:else if it.e.relation_id}
					<li class="note">
						<span class="date">{quand(it.e)}</span>
						<button type="button" class="texte lien-relation" onclick={() => onrelation?.(it.e.relation_id)}>{it.e.texte}</button>
					</li>
				{:else}
					<li class="note">
						<span class="date">{quand(it.e)}</span>
						{#if enEdition === it.e.id}
							{@render edition(it.e)}
						{:else}
							<span class="texte">
								{it.e.texte}
								{#if auteur(it.e) && auteur(it.e) !== 'Moi'}<small> · {auteur(it.e)}</small>{/if}
								{@render pj(it.e)}
							</span>
							{@render stylo(it.e)}
							{@render poubelle(it.e)}
						{/if}
					</li>
				{/if}
			{/each}
		</ul>
	</section>
{/each}

<style>
	.lien-relation {
		background: none;
		border: 0;
		padding: 0;
		font: inherit;
		color: inherit;
		text-align: left;
		text-decoration: underline;
		text-underline-offset: 3px;
		cursor: pointer;
	}
	.lien-relation:hover {
		color: var(--corail);
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
		margin-top: 1rem;
		min-width: 0;
	}
	h2 {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		margin: 0 0 0.75rem;
		font-size: 1rem;
	}
	.point {
		width: 0.6rem;
		height: 0.6rem;
		border-radius: 50%;
		background: var(--corail);
	}
	.fil,
	.cases {
		list-style: none;
		margin: 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
	}
	.tache {
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.8rem;
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
	}
	.tete {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		gap: 0.5rem;
	}
	.cases li,
	.note {
		display: flex;
		align-items: flex-start;
		gap: 0.6rem;
	}
	input[type='checkbox'] {
		width: 1.1rem;
		height: 1.1rem;
		flex: none;
		margin-top: 0.2rem;
	}
	.cases span,
	.edition {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.edition-boutons {
		display: flex;
		justify-content: flex-end;
		align-items: center;
		gap: 0.75rem;
	}
	.complement {
		margin-left: 0.35em;
		font-weight: 500;
		font-size: 0.8em;
		color: var(--texte-doux);
	}
	.texte-note {
		flex: 1;
		min-width: 0;
		overflow-wrap: anywhere;
		white-space: pre-line;
	}
	.texte-note small {
		color: var(--texte-doux);
	}
	.texte {
		flex: 1;
		min-width: 0;
		overflow-wrap: anywhere;
		white-space: pre-line;
	}
	.barre {
		color: var(--texte-doux);
		text-decoration: line-through;
	}
	.date {
		flex: none;
		width: 6.2rem;
		color: var(--texte-doux);
		font-size: 0.85rem;
		padding-top: 0.15rem;
	}
	.doux,
	small {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.message-fil {
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: 0.25rem;
	}
	.message-fil.moi {
		align-items: flex-end;
	}
	.bulle-ligne {
		display: flex;
		align-items: center;
		gap: 0.4rem;
		max-width: 85%;
	}
	.bulle {
		padding: 0.6rem 0.9rem;
		border-radius: 1rem;
		background: var(--erreur-fond);
		color: var(--texte);
		white-space: pre-line;
		overflow-wrap: anywhere;
	}
	.moi .bulle {
		background: var(--petrole);
		color: var(--carte);
	}
	.icone {
		flex: none;
		width: 2rem;
		height: 2rem;
		display: grid;
		place-items: center;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.icone.rond {
		border: 1px solid var(--bord);
		border-radius: 50%;
		color: var(--petrole);
	}
	.pj {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		margin: 0.25rem 0.4rem 0 0;
		padding: 0.35rem 0.7rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		font: inherit;
		font-size: 0.85rem;
		cursor: pointer;
	}
	@media (max-width: 600px) {
		.note {
			flex-wrap: wrap;
		}
		.date {
			width: 100%;
		}
	}
</style>
