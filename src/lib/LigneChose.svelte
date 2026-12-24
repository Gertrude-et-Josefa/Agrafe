<script>
	import { partenaireDeChose, lienPartenaire } from '#lib/fiches.svelte.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { nomEntreprise, nomClient, ref } from '#lib/referentiel.svelte.js';
	import { versChampJour } from '#lib/duree.js';
	import { taches, chronoSurChose, marquerChose, statutChose, statutsActifs, modifierTache } from '#lib/taches.svelte.js';
	import { chrono, pauser, reprendrePause } from '#lib/chrono.svelte.js';
	import { demanderArret } from '#lib/arret.svelte.js';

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
	const ficheClient = $derived(c.client_id ?? ref.entreprises.find((e) => e.id === c.entreprise_id)?.client_id ?? null);
	const date = (/** @type {string | null} */ d) => (d ? new Date(`${d.slice(0, 10)}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) : '');

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		try {
			await action();
		} catch (e) {
			onerreur(messageErreur(e));
		}
	}

	const st = $derived.by(() => {
		const x = statutChose(c);
		return !faite && x.ton === 'a_faire' && c.echeance && c.echeance < auj ? { libelle: 'En retard', ton: 'retard' } : x;
	});
	let menu = $state(false);
	async function supprimer() {
		menu = false;
		if (!(await confirmer(`Supprimer « ${c.titre} » ? Elle part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			const quand = new Date().toISOString();
			await modifierTache('choses_a_faire', c.id, { deleted_at: quand });
			c.deleted_at = quand;
			taches.choses = taches.choses.filter((x) => x.id !== c.id);
		});
	}
	/** @param {any} s */
	function choisirStatut(s) {
		menu = false;
		agir(async () => {
			if (s.cle === 'faite') return marquerChose(c, true);
			if (c.fait_le) await marquerChose(c, false);
			await modifierTache('choses_a_faire', c.id, { statut_id: s.id });
			c.statut_id = s.id;
		});
	}

	/** Stop : le chrono s'arrête pour de bon ; Agrafe demande si la chose est terminée */
	function stop() {
		agir(() => demanderArret());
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
	<span class="corps">
		<button type="button" class="titre" onclick={() => onouvrir?.(c)} disabled={!onouvrir}>
			<strong class:barre={faite}>{c.titre}{#if c.note}<span class="indice" title="Note"> ✎</span>{/if}</strong>
		</button>
		<span class="sous">
			{#if avecClient && ficheClient}<a href="/clients/{ficheClient}{c.entreprise_id ? `?onglet=${c.entreprise_id}` : ''}">{c.entreprise_id ? nomEntreprise(c.entreprise_id) : nomClient(c.client_id)}</a>{(faite ? c.fait_le : c.echeance) ? ' · ' : ''}{/if}{#if avecClient && !ficheClient && partenaireDeChose(c)}<a href={lienPartenaire(c)}>{partenaireDeChose(c)}</a>{(faite ? c.fait_le : c.echeance) ? ' · ' : ''}{/if}{faite ? (c.fait_le ? `fait le ${date(c.fait_le)}` : '') : date(c.echeance)}
		</span>
	</span>
	<span class="statut">
		<button type="button" class="badge {st.ton}" aria-haspopup="menu" aria-expanded={menu} title="Changer le statut" onclick={() => (menu = !menu)}>{st.libelle}</button>
		{#if menu}
			<span class="voile" role="presentation" onclick={() => (menu = false)}></span>
			<span class="menu" role="menu">
				{#each statutsActifs() as s (s.id)}
					<button
						type="button"
						role="menuitemradio"
						aria-checked={s.cle === 'faite' ? faite : !faite && (c.statut_id ? c.statut_id === s.id : s.cle === 'a_faire')}
						onclick={() => choisirStatut(s)}>{s.nom}</button
					>
				{/each}
				<hr />
				<button type="button" role="menuitem" class="supprimer" onclick={supprimer}>Supprimer</button>
			</span>
		{/if}
	</span>
	{#if !faite && client}
		{#if enMarche}
			<button type="button" class="lecture" aria-label="Pause" title="Pause" onclick={() => agir(() => pauser())}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M7 5h4v14H7zM13 5h4v14h-4z" fill="currentColor" /></svg>
			</button>
			<button type="button" class="action" aria-label="Arrêter le chrono" title="Stop" onclick={stop}>■ Stop</button>
		{:else if enPause}
			<button type="button" class="lecture" aria-label="Reprendre le chrono" title="Reprendre" onclick={() => agir(() => reprendrePause())}>
				<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M8 5l11 7-11 7z" fill="currentColor" /></svg>
			</button>
			<button type="button" class="action" aria-label="Arrêter le chrono" title="Stop" onclick={stop}>■ Stop</button>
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
		cursor: pointer;
	}
	.titre:disabled {
		cursor: default;
	}
	.sous a {
		color: inherit;
		text-decoration: none;
	}
	.sous a:hover {
		text-decoration: underline;
	}
	.indice {
		color: var(--texte-doux);
		font-weight: 400;
	}
	strong {
		font-weight: 500;
		color: var(--petrole);
	}
	.barre {
		color: var(--texte-doux);
		text-decoration: line-through;
		font-weight: 400;
	}
	.sous {
		color: var(--texte-doux);
		font-size: 0.8rem;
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
	.statut {
		position: relative;
		flex: none;
	}
	.statut .badge {
		border: 0;
		font-family: inherit;
		cursor: pointer;
		background: var(--gris-bleute);
		color: inherit;
	}
	.statut .badge.a_faire {
		background: #fbefc9;
		color: #6b4e00;
	}
	.statut .badge.en_cours {
		background: #e1e9fb;
		color: #1f3c8a;
	}
	.statut .badge.en_attente {
		background: #ffe4d9;
		color: #8a2a10;
	}
	.statut .badge.retard {
		background: var(--erreur-fond);
		color: var(--erreur);
	}
	.statut .badge.faite {
		background: var(--accent-clair);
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
	.lecture {
		flex: none;
		width: 1.9rem;
		height: 1.9rem;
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
