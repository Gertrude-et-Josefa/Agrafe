<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import ChampFiche from '#lib/ChampFiche.svelte';

	/**
	 * Sous-entrepôts d'une entreprise, sous le n° d'accise principal (encart Douanes) :
	 * n° d'accise du lieu et adresse. Corbeille de 30 jours pour la suppression.
	 * @type {{ entreprise: any }}
	 */
	let { entreprise } = $props();

	/** @type {any[]} */
	let liste = $state([]);
	let disponible = $state(true);
	let erreur = $state('');

	$effect(() => {
		const id = entreprise.id;
		supabase
			.from('entrepots')
			.select('id, accise, adresse, ordre, created_at')
			.eq('entreprise_id', id)
			.is('deleted_at', null)
			.order('ordre')
			.order('created_at')
			.then(({ data, error }) => {
				if (error) disponible = false;
				else liste = data ?? [];
			});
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

	function ajouter() {
		agir(async () => {
			const { data, error } = await supabase
				.from('entrepots')
				.insert({ espace_id: entreprise.espace_id, entreprise_id: entreprise.id, ordre: liste.length })
				.select('id, accise, adresse, ordre, created_at')
				.single();
			if (error) throw error;
			liste = [...liste, data];
		});
	}
	/** @param {any} x @param {'accise' | 'adresse'} champ @param {any} v */
	function maj(x, champ, v) {
		const valeur = String(v ?? '').trim() || null;
		if ((x[champ] ?? null) === valeur) return;
		agir(async () => {
			const { error } = await supabase.from('entrepots').update({ [champ]: valeur }).eq('id', x.id);
			if (error) throw error;
			x[champ] = valeur;
		});
	}
	/** @param {any} x */
	async function supprimer(x) {
		if (!(await confirmer(`Supprimer l'entrepôt ${x.accise ?? ''} ? Il part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			const { error } = await supabase.from('entrepots').update({ deleted_at: new Date().toISOString() }).eq('id', x.id);
			if (error) throw error;
			liste = liste.filter((y) => y.id !== x.id);
		});
	}
</script>

{#if disponible}
	<div class="entrepots">
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		{#each liste as x, i (x.id)}
			<div class="entrepot">
				<div class="champs">
					<ChampFiche champ={{ id: `ent-a-${x.id}`, nom: `Sous-entrepôt ${i + 1} : n° d'accise`, type: 'texte' }} valeur={x.accise} onsave={(v) => maj(x, 'accise', v)} />
					<ChampFiche champ={{ id: `ent-d-${x.id}`, nom: 'Adresse', type: 'texte' }} valeur={x.adresse} onsave={(v) => maj(x, 'adresse', v)} />
				</div>
				<button type="button" class="icone" aria-label="Supprimer cet entrepôt" title="Supprimer" onclick={() => supprimer(x)}>
					<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M5 7h14M10 7V5h4v2M7 7l1 12h8l1-12" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
				</button>
			</div>
		{/each}
		<button type="button" class="ajout" onclick={ajouter}>+ Entrepôt</button>
	</div>
{/if}

<style>
	.entrepots {
		display: flex;
		flex-direction: column;
		gap: 0.6rem;
		margin-top: 0.75rem;
	}
	.entrepot {
		display: flex;
		align-items: flex-start;
		gap: 0.4rem;
		margin-left: 0.6rem;
		padding-left: 0.9rem;
		border-left: 3px solid var(--citron);
	}
	.champs {
		flex: 1;
		min-width: 0;
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 12rem), 1fr));
		gap: 0.6rem 1rem;
	}
	.icone {
		flex: none;
		margin-top: 1.9rem;
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.ajout {
		align-self: flex-start;
		margin-left: 0.6rem;
		font: inherit;
		font-size: 0.85rem;
		padding: 0.3rem 0.8rem;
		border-radius: 999px;
		border: 1px dashed var(--bord);
		background: none;
		color: var(--petrole);
		cursor: pointer;
	}
</style>
