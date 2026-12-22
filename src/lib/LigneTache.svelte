<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { nomEntreprise, ref } from '#lib/referentiel.svelte.js';
	import { hms } from '#lib/duree.js';
	import { libelleTache, statutAffiche, ficheCatalogue, forfait, estFaite, changerStatut, statutCle, chronoSurTache, statutsActifs, taches, modifierTache } from '#lib/taches.svelte.js';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { chrono, pauser, arreter, reprendrePause, terminerPause } from '#lib/chrono.svelte.js';

	/**
	 * Une tâche en liste : nom, entreprise et échéance, statut, et l'action rapide
	 * (Prendre, ▶ chrono, ✓ Fait au forfait, Justificatif).
	 * @type {{ t: any, avecEntreprise?: boolean, placeReveil?: boolean, onouvrir: (t: any) => void, onerreur?: (m: string) => void }}
	 */
	let { t, avecEntreprise = true, placeReveil = false, onouvrir, onerreur = () => {} } = $props();

	const st = $derived(statutAffiche(t));
	const ficheClient = $derived(t.client_id ?? ref.entreprises.find((e) => e.id === t.entreprise_id)?.client_id ?? null);
	const aujourdhui = (() => {
		const d = new Date();
		return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
	})();
	const duree = $derived(forfait(t));
	const recurrente = $derived(!!ficheCatalogue(t.catalogue_id)?.recurrente);
	const echeance = $derived(t.echeance ? new Date(`${t.echeance}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) : '');

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		try {
			await action();
		} catch (e) {
			onerreur(messageErreur(e));
		}
	}

	// Chrono lancé sur cette tâche : en cours, ou en pause
	const enMarche = $derived(chrono.enCours?.tache_id === t.id);
	const enPause = $derived(!enMarche && chrono.pause?.tache_id === t.id);

	/** Stop : le chrono s'arrête et le temps est enregistré sur la tâche ; la tâche reste à faire */
	function stop() {
		agir(async () => {
			if (enMarche) await arreter();
			else if (enPause) await terminerPause();
		});
	}
	/** Fait pendant le chrono : le chrono s'arrête, puis la tâche passe en faite (seule action qui la termine) */
	function faiteAvecChrono() {
		const s = statutCle('faite');
		if (!s) return;
		agir(async () => {
			if (enMarche) await arreter();
			else if (enPause) await terminerPause();
			if (await changerStatut(t, s.id)) onouvrir(t);
		});
	}

	let menu = $state(false);
	/** @param {any} s */
	function choisirStatut(s) {
		menu = false;
		if (s.id === t.statut_id) return;
		agir(async () => {
			const provisoire = await changerStatut(t, s.id);
			if (provisoire) onouvrir(t);
		});
	}

	// Supprime cette échéance seulement : les autres tâches de la même assignation restent
	async function supprimer() {
		menu = false;
		if (!(await confirmer(`Supprimer « ${libelleTache(t)} » ? Elle part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			const quand = new Date().toISOString();
			await modifierTache('taches', t.id, { deleted_at: quand });
			t.deleted_at = quand;
			taches.liste = taches.liste.filter((x) => x.id !== t.id);
		});
	}

	function faite() {
		const s = statutCle('faite');
		if (!s) return;
		agir(async () => {
			const provisoire = await changerStatut(t, s.id);
			if (provisoire) onouvrir(t);
		});
	}
</script>

<li class="ligne">
	{#if !estFaite(t) && t.echeance === aujourdhui}
		<span class="reveil" title="À faire aujourd'hui" aria-label="À faire aujourd'hui">{@render reveil()}</span>
	{:else if placeReveil}
		<span class="reveil" aria-hidden="true"></span>
	{/if}
	<span class="corps">
		<button type="button" class="titre" onclick={() => onouvrir(t)}>
			<strong>{libelleTache(t)}{#if recurrente}<span class="rec" title="Récurrente"> ↻</span>{/if}{#if t.complement}<small class="complement">{t.complement}</small>{/if}</strong>
		</button>
		<span class="sous">
			{#if avecEntreprise && t.entreprise_id}
				{#if ficheClient}<a href="/clients/{ficheClient}?onglet={t.entreprise_id}">{nomEntreprise(t.entreprise_id)}</a>{:else}{nomEntreprise(t.entreprise_id)}{/if}{echeance ? ' · ' : ''}
			{/if}{echeance}
		</span>
	</span>
	<span class="statut">
		<button type="button" class="badge {st.ton}" aria-haspopup="menu" aria-expanded={menu} title="Changer le statut" onclick={() => (menu = !menu)}>{st.libelle}</button>
		{#if menu}
			<span class="voile" role="presentation" onclick={() => (menu = false)}></span>
			<span class="menu" role="menu">
				{#each statutsActifs() as s (s.id)}
					<button type="button" role="menuitemradio" aria-checked={t.statut_id === s.id} onclick={() => choisirStatut(s)}>{s.nom}</button>
				{/each}
				<hr />
				<button type="button" role="menuitem" class="supprimer" onclick={supprimer}>Supprimer</button>
			</span>
		{/if}
	</span>
	{#if t.demande_client}
		<button type="button" class="action sombre" onclick={() => { const s = statutCle('a_faire'); if (s) agir(() => changerStatut(t, s.id)); }}>Prendre</button>
	{:else if t.provisoire}
		<button type="button" class="action corail" onclick={() => onouvrir(t)}>Justificatif</button>
	{:else if estFaite(t)}
		{#if duree}<span class="duree">{hms(duree * 60)}</span>{/if}
	{:else if duree}
		<button type="button" class="action" onclick={faite}>✓ Fait · {hms(duree * 60)}</button>
	{:else if enMarche || enPause}
		{#if enMarche}
			<button type="button" class="lecture" aria-label="Pause" title="Pause" onclick={() => agir(() => pauser())}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M7 5h4v14H7zM13 5h4v14h-4z" fill="currentColor" /></svg>
			</button>
		{:else}
			<button type="button" class="lecture" aria-label="Reprendre le chrono" title="Reprendre" onclick={() => agir(() => reprendrePause())}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M8 5l11 7-11 7z" fill="currentColor" /></svg>
			</button>
		{/if}
		<button type="button" class="action" aria-label="Arrêter le chrono" title="Arrêter le chrono, la tâche reste à faire" onclick={stop}>
			<svg viewBox="0 0 24 24" width="12" height="12" aria-hidden="true" style="vertical-align: -1px"><path d="M6 6h12v12H6z" fill="currentColor" /></svg> Stop
		</button>
		<button type="button" class="action" aria-label="Marquer comme faite" title="Arrêter le chrono et marquer comme faite" onclick={faiteAvecChrono}>✓ Fait</button>
	{:else}
		<button type="button" class="lecture" aria-label="Lancer le chrono" title="Lancer le chrono" onclick={() => agir(() => chronoSurTache(t))}>
			<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M8 5l11 7-11 7z" fill="currentColor" /></svg>
		</button>
		<button type="button" class="action" aria-label="Marquer comme faite" title="Marquer comme faite, sans chrono" onclick={faite}>✓ Fait</button>
	{/if}
</li>

{#snippet reveil()}
	<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><circle cx="12" cy="13" r="7" fill="none" stroke="currentColor" stroke-width="2" /><path d="M12 9.5V13l2.5 1.5M4 5.5l3-2.5M20 5.5l-3-2.5M7 19l-1.5 2M17 19l1.5 2" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" /></svg>
{/snippet}

<style>
	.reveil {
		flex: none;
		width: 20px;
		display: grid;
		place-items: center;
		color: var(--erreur);
	}
	.ligne {
		display: flex;
		align-items: center;
		gap: 0.6rem;
		padding: 0.45rem 0.25rem;
		border-bottom: 1px solid var(--bord);
	}
	.corps {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-direction: column;
		align-items: flex-start;
	}
	.titre {
		max-width: 100%;
		text-align: left;
		font: inherit;
		font-size: 0.93rem;
		line-height: 1.3;
		background: none;
		border: 0;
		padding: 0;
		color: var(--petrole);
		cursor: pointer;
	}
	.sous a {
		color: inherit;
		text-decoration: none;
	}
	.sous a:hover {
		text-decoration: underline;
	}
	.corps strong {
		font-weight: 500;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.rec,
	.sous {
		color: var(--texte-doux);
		font-weight: 400;
	}
	.sous {
		font-size: 0.8rem;
	}
	.statut {
		position: relative;
		flex: none;
	}
	.voile {
		position: fixed;
		inset: 0;
		z-index: 20;
	}
	.menu {
		position: absolute;
		right: 0;
		top: calc(100% + 0.3rem);
		z-index: 21;
		display: flex;
		flex-direction: column;
		min-width: 10rem;
		padding: 0.35rem;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: var(--ombre);
	}
	.menu button {
		font: inherit;
		text-align: left;
		padding: 0.5rem 0.65rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
		white-space: nowrap;
	}
	.menu hr {
		border: 0;
		border-top: 1px solid var(--bord);
		margin: 0.25rem 0;
	}
	.menu .supprimer {
		color: var(--erreur);
	}
	.menu button[aria-checked='true'] {
		background: var(--accent-clair);
		font-weight: 600;
	}
	.badge {
		flex: none;
		border: 0;
		font-family: inherit;
		color: inherit;
		cursor: pointer;
		font-size: 0.8rem;
		font-weight: 600;
		padding: 0.2rem 0.6rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		white-space: nowrap;
	}
	.badge.a_faire {
		background: #fbefc9;
		color: #6b4e00;
	}
	.badge.en_cours {
		background: #e1e9fb;
		color: #1f3c8a;
	}
	.badge.en_attente,
	.badge.provisoire {
		background: #ffe4d9;
		color: #8a2a10;
	}
	.badge.retard {
		background: #fbe1d6;
		color: #8a2a10;
	}
	.badge.faite {
		background: var(--accent-clair);
	}
	.badge.demande {
		background: var(--corail);
		color: var(--petrole);
	}
	.action {
		flex: none;
		font: inherit;
		font-size: 0.85rem;
		font-weight: 600;
		padding: 0.35rem 0.7rem;
		border-radius: 999px;
		border: 1px solid var(--petrole);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
		white-space: nowrap;
	}
	.action.sombre {
		background: var(--petrole);
		color: #fff;
	}
	.action.corail {
		border-color: var(--corail);
	}
	.lecture {
		flex: none;
		width: 1.9rem;
		height: 1.9rem;
		display: grid;
		place-items: center;
		border-radius: 999px;
		border: 0;
		background: var(--citron);
		color: var(--petrole);
		cursor: pointer;
	}
	.duree {
		font-size: 0.85rem;
		color: var(--texte-doux);
		padding: 0 0.3rem;
	}
	@media (max-width: 480px) {
		.badge {
			display: none;
		}
	}
	.complement {
		margin-left: 0.35em;
		font-weight: 500;
		font-size: 0.8em;
		color: var(--texte-doux);
	}
</style>
