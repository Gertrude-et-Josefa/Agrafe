<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { chrono } from '#lib/chrono.svelte.js';
	import { taches } from '#lib/taches.svelte.js';

	/**
	 * Saisie d'un temps déjà passé sur une tâche ou une chose à faire : date, heure de début, durée.
	 * @type {{ espaceId?: string | null, lien: { client_id?: string | null, entreprise_id?: string | null, tache_id?: string | null, chose_id?: string | null, note?: string | null }, onajout?: () => void }}
	 */
	let { espaceId, lien, onajout } = $props();

	const p = (/** @type {number} */ n) => String(n).padStart(2, '0');
	const aujourdhui = () => {
		const d = new Date();
		return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`;
	};

	let ouvert = $state(false);
	let jour = $state('');
	let heure = $state('');
	let duree = $state('');
	let erreur = $state('');
	let occupe = $state(false);
	const uid = Math.random().toString(36).slice(2, 8);

	function ouvrir() {
		const d = new Date(Date.now() - 3600_000);
		jour = aujourdhui();
		heure = `${p(d.getHours())}:${p(d.getMinutes())}`;
		duree = '';
		erreur = '';
		ouvert = true;
	}

	/** « 1:30 », « 1h30 », « 1h », « 45 » (minutes), « 1,5h » → minutes @param {string} s */
	function minutes(s) {
		const t = s.trim().toLowerCase().replace(/\s+/g, '');
		let m = t.match(/^(\d+)[:h](\d{1,2})?(?:min)?$/);
		if (m) return Number(m[1]) * 60 + Number(m[2] ?? 0);
		m = t.match(/^(\d+(?:[.,]\d+)?)h$/);
		if (m) return Math.round(Number(m[1].replace(',', '.')) * 60);
		m = t.match(/^(\d+)(?:min|mn|m)?$/);
		if (m) return Number(m[1]);
		return NaN;
	}

	/** @param {SubmitEvent} e */
	async function enregistrer(e) {
		e.preventDefault();
		erreur = '';
		const min = minutes(duree);
		const debut = new Date(`${jour}T${heure || '00:00'}:00`);
		if (!jour || isNaN(debut.getTime())) return void (erreur = 'Date ou heure de début invalide.');
		if (!min || isNaN(min) || min <= 0) return void (erreur = 'Durée invalide (ex. 1:30 ou 45).');
		occupe = true;
		try {
			const { error } = await supabase.from('temps').insert({
				espace_id: espaceId || taches.espaceId,
				debut: debut.toISOString(),
				fin: new Date(debut.getTime() + min * 60_000).toISOString(),
				client_id: lien.client_id ?? null,
				...(lien.entreprise_id ? { entreprise_id: lien.entreprise_id } : {}),
				...(lien.tache_id ? { tache_id: lien.tache_id } : {}),
				...(lien.chose_id ? { chose_id: lien.chose_id } : {}),
				note: lien.note ?? null
			});
			if (error) throw error;
			ouvert = false;
			chrono.version++;
			onajout?.();
		} catch (err) {
			erreur = messageErreur(err);
		}
		occupe = false;
	}
</script>

{#if ouvert}
	<form class="saisie" onsubmit={enregistrer}>
		<div class="champs">
			<div>
				<label for="st-jour-{uid}">Date</label>
				<input id="st-jour-{uid}" type="date" bind:value={jour} required />
			</div>
			<div>
				<label for="st-heure-{uid}">Début</label>
				<input id="st-heure-{uid}" type="time" bind:value={heure} required />
			</div>
			<div>
				<label for="st-duree-{uid}">Durée</label>
				<input id="st-duree-{uid}" type="text" inputmode="numeric" placeholder="1:30" bind:value={duree} required />
			</div>
		</div>
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		<div class="pied">
			<button type="button" class="lien" onclick={() => (ouvert = false)}>Annuler</button>
			<button type="submit" class="bouton petit" disabled={occupe}>Enregistrer</button>
		</div>
	</form>
{:else}
	<button type="button" class="bouton secondaire petit" onclick={ouvrir}>+ Saisir un temps</button>
{/if}

<style>
	.saisie {
		display: flex;
		flex-direction: column;
		gap: 0.5rem;
		margin-top: 0.5rem;
	}
	.champs {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(7rem, 1fr));
		gap: 0.5rem;
	}
	.champs > div {
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
		min-width: 0;
	}
	.champs input {
		width: 100%;
		box-sizing: border-box;
	}
	.pied {
		display: flex;
		justify-content: flex-end;
		align-items: center;
		gap: 0.75rem;
	}
</style>
