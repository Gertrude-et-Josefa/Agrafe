<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { taches } from '#lib/taches.svelte.js';
	import { auteur, ouvrirPieceJointe } from '#lib/suivi.svelte.js';
	import { fiches, partenaireDeChose, lienPartenaire } from '#lib/fiches.svelte.js';

	/**
	 * Suivi du cabinet : les notes des choses à faire qui ne sont liées à aucun client
	 * (un partenaire, ou personne), rangées mois par mois comme le suivi d'une entreprise.
	 * Avec organismeId : seulement les choses à faire liées à cet organisme ou à ses personnes.
	 * @type {{ espaceId: string | null, organismeId?: string | null, titre?: boolean }}
	 */
	let { espaceId, organismeId = null, titre = true } = $props();
	const chosesOrganisme = $derived.by(() => {
		if (!organismeId) return null;
		const personnes = new Set(fiches.contacts.filter((c) => c.organisme_id === organismeId).map((c) => c.id));
		return taches.choses.filter((c) => c.organisme_id === organismeId || (c.contact_id && personnes.has(c.contact_id))).map((c) => c.id);
	});

	const MOIS = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
	/** @type {any[]} */
	let entrees = $state([]);
	/** @type {any[]} */
	let fichiers = $state([]);
	let charge = $state(false);
	let erreur = $state('');

	$effect(() => {
		const esp = espaceId;
		const ids = chosesOrganisme;
		if (!esp) return;
		if (ids && !ids.length) {
			entrees = [];
			charge = true;
			return;
		}
		charge = false;
		(async () => {
			try {
				let q = supabase.from('suivi').select('*').eq('espace_id', esp);
				q = ids ? q.in('chose_note_id', ids) : q.is('client_id', null).is('entreprise_id', null);
				const { data, error } = await q
					.is('deleted_at', null)
					.order('date_suivi', { ascending: false })
					.order('created_at', { ascending: false });
				if (error) throw error;
				entrees = data ?? [];
				const idsNotes = entrees.map((e) => e.id);
				if (idsNotes.length) {
					const f = await supabase.from('fichiers').select('*').in('suivi_id', idsNotes).is('deleted_at', null);
					fichiers = f.data ?? [];
				}
			} catch (e) {
				erreur = messageErreur(e);
			}
			charge = true;
		})();
	});

	const choseDe = (/** @type {string | null} */ id) => (id ? taches.choses.find((c) => c.id === id) : null);

	// Mois → cartes par chose à faire (ses notes), puis notes isolées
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
			const cid = e.chose_note_id ?? e.chose_id;
			if (cid) {
				const k = `${cle}:${cid}`;
				let carte = cartes.get(k);
				if (!carte) {
					carte = { id: k, chose: choseDe(cid), notes: [] };
					cartes.set(k, carte);
					g.items.push(carte);
				}
				carte.notes.push(e);
			} else g.items.push({ id: e.id, chose: null, notes: [e] });
		}
		return [...groupes.values()].sort((a, b) => b.cle.localeCompare(a.cle));
	});

	/** @param {any} e */
	const quand = (e) => {
		const d = new Date(`${e.date_suivi}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' });
		const h = new Date(e.created_at).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
		return `${d} · ${h}`;
	};
	/** Pièce jointe : fenêtre réservée pendant le clic (Safari) @param {any} f */
	function ouvrir(f) {
		ouvrirPieceJointe(f).catch((e) => (erreur = messageErreur(e)));
	}
</script>

<section class:carte={titre}>
	{#if titre}<h2>Suivi</h2>{/if}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
	{#each mois as m (m.cle)}
		<h3 class="mois">{m.titre}</h3>
		<ul class="items">
			{#each m.items as it (it.id)}
				<li class="item">
					{#if it.chose}
						<p class="chose">
							<strong class:faite={!!it.chose.fait_le}>{it.chose.titre}</strong>
							{#if partenaireDeChose(it.chose)}<a href={lienPartenaire(it.chose)}>{partenaireDeChose(it.chose)}</a>{/if}
						</p>
					{/if}
					{#each it.notes as e (e.id)}
						<div class="note">
							<span class="date">{quand(e)}</span>
							<div class="texte">
								<p>{e.texte}</p>
								{#each fichiers.filter((f) => f.suivi_id === e.id) as f (f.id)}
									<button type="button" class="joint" onclick={() => ouvrir(f)}>{f.nom}</button>
								{/each}
								{#if auteur(e)}<small class="doux">{auteur(e)}</small>{/if}
							</div>
						</div>
					{/each}
				</li>
			{/each}
		</ul>
	{:else}
		{#if charge && !erreur}<p class="doux">Rien pour l'instant.</p>{/if}
	{/each}
</section>

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		min-width: 0;
	}
	.mois {
		margin: 1.25rem 0 0.5rem;
		font-size: 0.95rem;
		color: var(--petrole);
	}
	.mois:first-of-type {
		margin-top: 0.25rem;
	}
	.items {
		list-style: none;
		margin: 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
	}
	.item {
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.6rem 0.8rem;
	}
	.chose {
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 0.25rem 0.6rem;
		margin: 0 0 0.35rem;
	}
	.chose a {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	.faite {
		text-decoration: line-through;
		color: var(--texte-doux);
	}
	.note {
		display: flex;
		gap: 0.75rem;
		padding: 0.25rem 0;
	}
	.date {
		flex: none;
		width: 6.5rem;
		color: var(--texte-doux);
		font-size: 0.82rem;
		padding-top: 0.1rem;
	}
	.texte {
		min-width: 0;
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: 0.2rem;
	}
	.texte p {
		margin: 0;
		white-space: pre-wrap;
		overflow-wrap: anywhere;
	}
	.joint {
		background: none;
		border: 0;
		padding: 0;
		font: inherit;
		font-size: 0.85rem;
		color: var(--petrole);
		text-decoration: underline;
		cursor: pointer;
	}
	.doux {
		color: var(--texte-doux);
		font-size: 0.8rem;
	}
</style>
