<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { nomEntreprise, nomClient } from '#lib/referentiel.svelte.js';
	import { versChampJour } from '#lib/duree.js';
	import { chronoSurChose, marquerChose } from '#lib/taches.svelte.js';
	import { chrono, pauser, arreter, reprendrePause, terminerPause } from '#lib/chrono.svelte.js';

	/**
	 * Une chose à faire : case à cocher, réveil si c'est pour aujourd'hui, et
	 * chrono (▶, pause, stop) quand elle est liée à un client.
	 * @type {{ c: any, avecClient?: boolean, placeReveil?: boolean, onouvrir?: (c: any) => void, onerreur?: (m: string) => void }}
	 */
	let { c, avecClient = true, placeReveil = false, onouvrir = undefined, onerreur = () => {} } = $props();

	const auj = versChampJour(new Date());
	const faite = $derived(!!c.fait_le);
	const enMarche = $derived(chrono.enCours?.chose_id === c.id);
	const enPause = $derived(!enMarche && chrono.pause?.chose_id === c.id);
	const client = $derived(c.client_id || c.entreprise_id);
	const date = (/** @type {string | null} */ d) => (d ? new Date(`${d.slice(0, 10)}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) : '');

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		try {
			await action();
		} catch (e) {
			onerreur(messageErreur(e));
		}
	}

	/** Stop : le temps est enregistré et la chose est faite */
	function stop() {
		agir(async () => {
			if (enMarche) await arreter();
			else if (enPause) await terminerPause();
			await marquerChose(c, true);
		});
	}
</script>

<li class="chose">
	{#if !faite && c.echeance === auj}
		<span class="reveil" title="À faire aujourd'hui" aria-label="À faire aujourd'hui">
			<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><circle cx="12" cy="13" r="7" fill="none" stroke="currentColor" stroke-width="2" /><path d="M12 9.5V13l2.5 1.5M4 5.5l3-2.5M20 5.5l-3-2.5M7 19l-1.5 2M17 19l1.5 2" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" /></svg>
		</span>
	{:else if placeReveil}
		<span class="reveil" aria-hidden="true"></span>
	{/if}
	<input type="checkbox" checked={faite} aria-label="Fait : {c.titre}" onchange={(e) => agir(() => marquerChose(c, e.currentTarget.checked))} />
	<button type="button" class="corps" onclick={() => onouvrir?.(c)} disabled={!onouvrir}>
		<strong class:barre={faite}>{c.titre}{#if c.note}<span class="indice" title="Note"> ✎</span>{/if}</strong>
		<span class="sous">
			{[avecClient ? (c.entreprise_id ? nomEntreprise(c.entreprise_id) : c.client_id ? nomClient(c.client_id) : '') : '', faite ? `fait le ${date(c.fait_le)}` : date(c.echeance)]
				.filter(Boolean)
				.join(' · ')}
		</span>
	</button>
	{#if !faite && c.echeance && c.echeance < auj}<span class="badge retard">En retard</span>{/if}
	{#if !faite && client}
		{#if enMarche}
			<button type="button" class="lecture" aria-label="Pause" title="Pause" onclick={() => agir(() => pauser())}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M7 5h4v14H7zM13 5h4v14h-4z" fill="currentColor" /></svg>
			</button>
			<button type="button" class="action" aria-label="Arrêter : fait" title="Stop : fait" onclick={stop}>■ Stop</button>
		{:else if enPause}
			<button type="button" class="lecture" aria-label="Reprendre le chrono" title="Reprendre" onclick={() => agir(() => reprendrePause())}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M8 5l11 7-11 7z" fill="currentColor" /></svg>
			</button>
			<button type="button" class="action" aria-label="Arrêter : fait" title="Stop : fait" onclick={stop}>■ Stop</button>
		{:else}
			<button type="button" class="lecture" aria-label="Lancer le chrono" title="Lancer le chrono" onclick={() => agir(() => chronoSurChose(c))}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M8 5l11 7-11 7z" fill="currentColor" /></svg>
			</button>
		{/if}
	{/if}
</li>

<style>
	.chose {
		display: flex;
		align-items: center;
		gap: 0.6rem;
		padding: 0.6rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.reveil {
		flex: none;
		width: 20px;
		display: grid;
		place-items: center;
		color: var(--erreur);
	}
	input {
		width: 1.1rem;
		height: 1.1rem;
		flex: none;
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
		cursor: pointer;
	}
	.corps:disabled {
		cursor: default;
	}
	.indice {
		color: var(--texte-doux);
		font-weight: 400;
	}
	strong {
		color: var(--petrole);
	}
	.barre {
		color: var(--texte-doux);
		text-decoration: line-through;
		font-weight: 400;
	}
	.sous {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.badge {
		flex: none;
		font-size: 0.8rem;
		font-weight: 600;
		padding: 0.2rem 0.6rem;
		border-radius: 999px;
		white-space: nowrap;
	}
	.retard {
		background: var(--erreur-fond);
		color: var(--erreur);
	}
	.lecture {
		flex: none;
		width: 2.1rem;
		height: 2.1rem;
		display: grid;
		place-items: center;
		border: 0;
		border-radius: 50%;
		background: var(--citron);
		color: var(--petrole);
		cursor: pointer;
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
</style>
