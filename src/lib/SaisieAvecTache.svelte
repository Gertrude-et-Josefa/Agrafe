<script>
	import { taches, libelleTache, estFaite } from '#lib/taches.svelte.js';

	/**
	 * Zone de texte où « / » propose les tâches de l'entreprise (modification d'une note).
	 * La tâche choisie s'affiche en pastille sous la zone.
	 * @type {{ id: string, entrepriseId: string, valeur: string, tache: { id?: string, nouvelle?: string, libelle: string } | null, rows?: number, onechap?: () => void }}
	 */
	let { id, entrepriseId, valeur = $bindable(), tache = $bindable(), rows = 3, onechap = () => {} } = $props();

	/** @type {HTMLTextAreaElement | undefined} */
	let champ = $state();
	/** @type {{ debut: number, fin: number, requete: string } | null} */
	let jeton = $state(null);
	let surligne = $state(0);
	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

	function reperer() {
		const fin = champ?.selectionStart ?? valeur.length;
		const avant = valeur.slice(0, fin);
		const m = avant.match(/(^|\s)\/([^/\n]{0,40})$/);
		if (!m || m[2].startsWith('-') || avant.endsWith('//') || /(^|\s)\/\/[^\n]*$/.test(avant)) {
			jeton = null;
			return;
		}
		jeton = { debut: fin - m[2].length - 1, fin, requete: m[2] };
		surligne = 0;
	}

	const propositions = $derived.by(() => {
		if (!jeton) return [];
		const q = sansAccent(jeton.requete.trim());
		const liste = taches.liste
			.filter((t) => t.entreprise_id === entrepriseId && !estFaite(t) && !t.deleted_at)
			.sort((a, b) => (a.echeance ?? '9').localeCompare(b.echeance ?? '9'))
			.map((t) => ({ id: t.id, libelle: t.complement ? `${libelleTache(t)} ${t.complement}` : libelleTache(t), echeance: t.echeance }))
			.filter((t) => !q || sansAccent(t.libelle).includes(q))
			.slice(0, 6);
		/** @type {{ id?: string, nouvelle?: string, libelle: string, echeance?: string | null }[]} */
		const res = [...liste];
		const nom = jeton.requete.trim();
		if (nom && !liste.some((t) => sansAccent(t.libelle) === q)) res.push({ nouvelle: nom, libelle: `+ Nouvelle tâche « ${nom} »` });
		return res;
	});

	/** @param {{ id?: string, nouvelle?: string, libelle: string }} p */
	function choisir(p) {
		if (!jeton) return;
		valeur = (valeur.slice(0, jeton.debut) + valeur.slice(jeton.fin)).replace(/ {2,}/g, ' ');
		tache = p.nouvelle ? { nouvelle: p.nouvelle, libelle: p.nouvelle } : { id: p.id, libelle: p.libelle };
		const pos = jeton.debut;
		jeton = null;
		queueMicrotask(() => champ?.setSelectionRange(pos, pos));
		champ?.focus();
	}

	/** @param {KeyboardEvent} e */
	function touche(e) {
		if (e.key === 'Escape' && !propositions.length) return onechap();
		if (!propositions.length) return;
		if (e.key === 'ArrowDown') {
			e.preventDefault();
			surligne = (surligne + 1) % propositions.length;
		} else if (e.key === 'ArrowUp') {
			e.preventDefault();
			surligne = (surligne - 1 + propositions.length) % propositions.length;
		} else if (e.key === 'Enter' || e.key === 'Tab') {
			e.preventDefault();
			choisir(propositions[surligne]);
		} else if (e.key === 'Escape') jeton = null;
	}

	const echeanceCourte = (/** @type {string | null | undefined} */ d) => (d ? new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' }) : '');
</script>

<div class="zone">
	<!-- svelte-ignore a11y_autofocus -->
	<textarea
		{id}
		{rows}
		autofocus
		bind:this={champ}
		bind:value={valeur}
		oninput={reperer}
		onclick={reperer}
		onkeydown={touche}
		onkeyup={(e) => e.key.startsWith('Arrow') || reperer()}
		onblur={() => setTimeout(() => (jeton = null), 150)}
		role="combobox"
		aria-expanded={propositions.length > 0}
		aria-controls="{id}-taches"
		aria-autocomplete="list"
	></textarea>
	{#if propositions.length}
		<ul id="{id}-taches" role="listbox" aria-label="Tâches">
			{#each propositions as p, i (p.id ?? p.libelle)}
				<li role="option" aria-selected={i === surligne}>
					<button type="button" onmousedown={(e) => e.preventDefault()} onclick={() => choisir(p)}>
						<span>{p.libelle}</span><small>{echeanceCourte(p.echeance)}</small>
					</button>
				</li>
			{/each}
		</ul>
	{/if}
</div>
{#if tache}
	<span class="pastille">{tache.libelle}<button type="button" aria-label="Retirer la tâche" onclick={() => (tache = null)}>×</button></span>
{/if}

<style>
	.zone {
		position: relative;
	}
	textarea {
		width: 100%;
		box-sizing: border-box;
		resize: vertical;
	}
	[role='listbox'] {
		position: absolute;
		left: 0.5rem;
		top: calc(100% - 0.5rem);
		z-index: 20;
		list-style: none;
		margin: 0;
		padding: 0.35rem;
		width: min(320px, calc(100% - 1rem));
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: var(--ombre);
	}
	[role='listbox'] button {
		width: 100%;
		display: flex;
		justify-content: space-between;
		gap: 0.5rem;
		font: inherit;
		text-align: left;
		padding: 0.5rem 0.6rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
	}
	[aria-selected='true'] button {
		background: var(--accent-clair);
	}
	small {
		color: var(--texte-doux);
	}
	.pastille {
		display: inline-flex;
		align-self: flex-start;
		align-items: center;
		gap: 0.3rem;
		padding: 0.25rem 0.4rem 0.25rem 0.75rem;
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
		font-size: 0.9rem;
		max-width: 100%;
		overflow: hidden;
		text-overflow: ellipsis;
	}
	.pastille button {
		border: 0;
		background: transparent;
		font-size: 1.1rem;
		line-height: 1;
		cursor: pointer;
		color: inherit;
	}
</style>
