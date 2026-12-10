<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { nomEntreprise } from '#lib/referentiel.svelte.js';
	import { hms } from '#lib/duree.js';
	import { libelleTache, statutAffiche, ficheCatalogue, forfait, estFaite, changerStatut, statutCle, chronoSurTache } from '#lib/taches.svelte.js';
	import { chrono, pauser, arreter, reprendrePause, terminerPause } from '#lib/chrono.svelte.js';

	/**
	 * Une tâche en liste : nom, entreprise et échéance, statut, et l'action rapide
	 * (Prendre, ▶ chrono, ✓ Fait au forfait, Justificatif).
	 * @type {{ t: any, avecEntreprise?: boolean, onouvrir: (t: any) => void, onerreur?: (m: string) => void }}
	 */
	let { t, avecEntreprise = true, onouvrir, onerreur = () => {} } = $props();

	const st = $derived(statutAffiche(t));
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

	/** Stop : le temps est enregistré sur la tâche et la tâche est faite */
	function stop() {
		agir(async () => {
			if (enMarche) await arreter();
			else if (enPause) await terminerPause();
			const s = statutCle('faite');
			if (s && (await changerStatut(t, s.id))) onouvrir(t);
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
	<button type="button" class="corps" onclick={() => onouvrir(t)}>
		<strong>{libelleTache(t)}{#if recurrente}<span class="rec" title="Récurrente"> ↻</span>{/if}</strong>
		<span class="sous">{[avecEntreprise ? nomEntreprise(t.entreprise_id) : '', echeance].filter(Boolean).join(' · ')}</span>
	</button>
	<span class="badge {st.ton}">{st.libelle}</span>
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
		<button type="button" class="action" aria-label="Arrêter : tâche faite" title="Stop : tâche faite" onclick={stop}>
			<svg viewBox="0 0 24 24" width="12" height="12" aria-hidden="true" style="vertical-align: -1px"><path d="M6 6h12v12H6z" fill="currentColor" /></svg> Stop
		</button>
	{:else}
		<button type="button" class="lecture" aria-label="Lancer le chrono" title="Lancer le chrono" onclick={() => agir(() => chronoSurTache(t))}>
			<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M8 5l11 7-11 7z" fill="currentColor" /></svg>
		</button>
		<button type="button" class="action" aria-label="Marquer comme faite" title="Marquer comme faite, sans chrono" onclick={faite}>✓ Fait</button>
	{/if}
</li>

<style>
	.ligne {
		display: flex;
		align-items: center;
		gap: 0.6rem;
		padding: 0.6rem 0.25rem;
		border-bottom: 1px solid var(--bord);
	}
	.corps {
		flex: 1;
		min-width: 0;
		display: flex;
		flex-direction: column;
		text-align: left;
		font: inherit;
		background: none;
		border: 0;
		padding: 0;
		color: var(--petrole);
		cursor: pointer;
	}
	.corps strong {
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.rec,
	.sous {
		color: var(--texte-doux);
		font-weight: 400;
	}
	.sous {
		font-size: 0.85rem;
	}
	.badge {
		flex: none;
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
		width: 2.2rem;
		height: 2.2rem;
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
</style>
