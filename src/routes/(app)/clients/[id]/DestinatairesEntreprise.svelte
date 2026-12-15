<script>
	import { confirmer } from '#lib/confirmation.svelte.js';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import ChampFiche from '#lib/ChampFiche.svelte';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { ref } from '#lib/referentiel.svelte.js';

	/**
	 * Destinataires des DAE (clients des clients) : un annuaire commun à l'espace,
	 * chaque destinataire rattaché à une ou plusieurs entreprises.
	 * @type {{ entreprise: any }}
	 */
	let { entreprise } = $props();

	const STATUTS = ['Entrepositaire agréé', 'Destinataire enregistré', 'Destinataire enregistré à titre temporaire', 'Organisme exonéré', 'Exportation'];

	let erreur = $state('');
	/** @type {any[]} annuaire de l'espace */
	let annuaire = $state([]);
	/** @type {any[]} rattachements de l'espace */
	let liens = $state([]);
	let ajout = $state('');

	$effect(() => {
		const espace = entreprise.espace_id;
		Promise.all([
			supabase.from('destinataires').select('*').eq('espace_id', espace).is('deleted_at', null).order('nom'),
			supabase.from('destinataires_entreprises').select('*').eq('espace_id', espace).is('deleted_at', null)
		]).then(([d, l]) => {
			if (d.error || l.error) return (erreur = messageErreur(d.error ?? l.error));
			annuaire = d.data ?? [];
			liens = l.data ?? [];
		});
	});

	const miens = $derived(
		liens
			.filter((l) => l.entreprise_id === entreprise.id)
			.map((l) => ({ lien: l, d: annuaire.find((d) => d.id === l.destinataire_id) }))
			.filter((x) => x.d)
			.sort((a, b) => a.d.nom.localeCompare(b.d.nom))
	);
	const disponibles = $derived(
		annuaire
			.filter((d) => !d.archived_at && !miens.some((m) => m.d.id === d.id))
			.map((d) => ({ id: d.id, libelle: d.nom, detail: [d.accise, d.tva].filter(Boolean).join(' · ') }))
	);
	/** Autres entreprises qui utilisent ce destinataire @param {string} id */
	const ailleurs = (id) =>
		liens
			.filter((l) => l.destinataire_id === id && l.entreprise_id !== entreprise.id)
			.map((l) => ref.entreprises.find((e) => e.id === l.entreprise_id)?.nom)
			.filter(Boolean)
			.join(', ');

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {string} destinataireId */
	const rattacher = (destinataireId) =>
		agir(async () => {
			if (!destinataireId) return;
			const { data, error } = await supabase
				.from('destinataires_entreprises')
				.insert({ espace_id: entreprise.espace_id, destinataire_id: destinataireId, entreprise_id: entreprise.id })
				.select()
				.single();
			if (error) throw error;
			liens = [...liens, data];
			ajout = '';
		});

	/** @param {string} nom */
	async function creer(nom) {
		const { data, error } = await supabase.from('destinataires').insert({ espace_id: entreprise.espace_id, nom: nom.trim() }).select().single();
		if (error) throw error;
		annuaire = [...annuaire, data];
		return data.id;
	}

	/** @param {any} d @param {string} colonne @param {any} v */
	const maj = (d, colonne, v) =>
		agir(async () => {
			const valeur = typeof v === 'string' ? v.trim() || null : (v ?? null);
			if (colonne === 'nom' && !valeur) return;
			const { error } = await supabase.from('destinataires').update({ [colonne]: valeur }).eq('id', d.id);
			if (error) throw error;
			d[colonne] = valeur;
		});

	/** @param {any} x */
	const retirer = (x) =>
		agir(async () => {
			if (!(await confirmer(`Retirer ${x.d.nom} des destinataires de ${entreprise.nom} ?`))) return;
			const { error } = await supabase.from('destinataires_entreprises').update({ deleted_at: new Date().toISOString() }).eq('id', x.lien.id);
			if (error) throw error;
			liens = liens.filter((l) => l.id !== x.lien.id);
		});
</script>

<div class="ajout">
	<label for="dest-ajout" class="visuellement-cache">Ajouter un destinataire</label>
	<ChoixCreation
		id="dest-ajout"
		bind:value={ajout}
		options={disponibles}
		vide="Ajouter un destinataire"
		nouveau="Nouveau destinataire"
		oncreer={creer}
		onchoix={rattacher}
	/>
</div>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#each miens as x (x.d.id)}
	{@const d = x.d}
	<section class="carte">
		<div class="entete">
			<h3>{d.nom}</h3>
			<button type="button" class="lien" onclick={() => retirer(x)}>Retirer</button>
		</div>
		{#if ailleurs(d.id)}<p class="ailleurs">Aussi pour : {ailleurs(d.id)}</p>{/if}
		<div class="deux">
			<div class="large"><ChampFiche champ={{ id: `d-nom-${d.id}`, nom: 'Nom', type: 'texte' }} valeur={d.nom} onsave={(v) => maj(d, 'nom', v)} /></div>
			<div class="champ">
				<label for="d-statut-{d.id}">Statut</label>
				<select id="d-statut-{d.id}" value={d.statut ?? ''} onchange={(e) => maj(d, 'statut', e.currentTarget.value)}>
					<option value=""></option>
					{#each STATUTS as s (s)}<option value={s}>{s}</option>{/each}
					{#if d.statut && !STATUTS.includes(d.statut)}<option value={d.statut}>{d.statut}</option>{/if}
				</select>
			</div>
			<ChampFiche champ={{ id: `d-pays-${d.id}`, nom: 'Pays', type: 'texte' }} valeur={d.pays} onsave={(v) => maj(d, 'pays', v)} />
			<ChampFiche champ={{ id: `d-tva-${d.id}`, nom: 'N° TVA', type: 'texte' }} valeur={d.tva} onsave={(v) => maj(d, 'tva', v)} />
			<ChampFiche champ={{ id: `d-acc-${d.id}`, nom: "N° d'accise", type: 'texte' }} valeur={d.accise} onsave={(v) => maj(d, 'accise', v)} />
			<ChampFiche champ={{ id: `d-ent-${d.id}`, nom: "N° d'entrepôt", type: 'texte' }} valeur={d.entrepot} onsave={(v) => maj(d, 'entrepot', v)} />
			<div class="large"><ChampFiche champ={{ id: `d-adr-${d.id}`, nom: 'Adresse', type: 'adresse' }} valeur={d.adresse} onsave={(v) => maj(d, 'adresse', v)} /></div>
		</div>
	</section>
{/each}

<style>
	.ajout {
		max-width: 26rem;
		margin-bottom: 1rem;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.1rem 1.25rem;
		margin-bottom: 1rem;
	}
	.entete {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 1rem;
	}
	.entete h3 {
		margin: 0;
	}
	.ailleurs {
		margin: 0.25rem 0 0;
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.deux {
		display: grid;
		grid-template-columns: 1fr 1fr;
		gap: 0.9rem 1rem;
		margin-top: 0.9rem;
	}
	.large {
		grid-column: 1 / -1;
	}
	.champ {
		display: flex;
		flex-direction: column;
		gap: 0;
	}
	.champ label {
		font-weight: 600;
		font-size: 0.9rem;
		margin: 0 0 0.35rem;
	}
	.champ select {
		width: 100%;
	}
	@media (max-width: 560px) {
		.deux {
			grid-template-columns: 1fr;
		}
	}
</style>
