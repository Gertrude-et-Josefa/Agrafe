<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { nomEntreprise } from '#lib/referentiel.svelte.js';
	import { hm, secondes } from '#lib/duree.js';
	import StatutTemps from '#lib/StatutTemps.svelte';
	import { suivi, chargerParTache, cocher } from '#lib/suivi.svelte.js';
	import AjoutLien from '#lib/AjoutLien.svelte';
	import LiensAffiches from '#lib/LiensAffiches.svelte';
	import { chargerLiens, liensDeLaTache, ajouterLien, retirerLien } from '#lib/liens.svelte.js';
	import { ref } from '#lib/referentiel.svelte.js';
	import {
		libelleTache,
		statutsActifs,
		statutCle,
		ficheCatalogue,
		forfait,
		estFaite,
		changerStatut,
		chronoSurTache,
		fichiersDe,
		deposerJustificatif,
		ouvrirFichier,
		modifierTache
	} from '#lib/taches.svelte.js';

	/**
	 * Le détail d'une tâche : statut, justificatif, temps et facturation.
	 * @type {{ t: any, onfermer: () => void }}
	 */
	let { t, onfermer } = $props();

	let erreur = $state('');
	let envoi = $state(false);
	/** @type {any[]} temps rattachés à la tâche */
	let temps = $state([]);

	const cat = $derived(ficheCatalogue(t.catalogue_id));
	const duree = $derived(forfait(t));
	const fichiers = $derived(fichiersDe(t.id));
	const echeance = $derived(t.echeance ? new Date(`${t.echeance}T00:00:00`).toLocaleDateString('fr-FR') : '');

	$effect(() => {
		const id = t.id;
		void t.temps_id;
		supabase
			.from('temps')
			.select('id, debut, fin, facturable, facture, paye')
			.eq('tache_id', id)
			.is('deleted_at', null)
			.then(({ data }) => (temps = data ?? []));
	});
	$effect(() => {
		chargerParTache(t.id);
		chargerLiens('tache_id', [t.id]);
	});
	let ajoutLien = $state(false);
	const liensTache = $derived(liensDeLaTache(t.id));
	const aCocher = $derived(suivi.parTache[t.id] ?? []);
	const clientId = $derived(t.client_id ?? ref.entreprises.find((e) => e.id === t.entreprise_id)?.client_id ?? null);
	const total = $derived(temps.reduce((s, x) => s + (x.fin ? secondes(x.debut, x.fin) : 0), 0) / 60);

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {Event} e */
	function deposer(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const f = input.files?.[0];
		if (!f) return;
		envoi = true;
		agir(async () => {
			await deposerJustificatif(t, f);
			input.value = '';
		}).finally(() => (envoi = false));
	}

	/** @param {any} x @param {Record<string, boolean>} champs */
	function majTemps(x, champs) {
		agir(async () => {
			const { error } = await supabase.from('temps').update(champs).eq('id', x.id);
			if (error) throw error;
			Object.assign(x, champs);
		});
	}
</script>

<aside class="panneau" aria-label="Tâche">
	<div class="tete">
		<div>
			<h2>{libelleTache(t)}</h2>
			<p class="sous">{[nomEntreprise(t.entreprise_id), echeance && `échéance ${echeance}`].filter(Boolean).join(' · ')}</p>
		</div>
		<button type="button" class="fermer" aria-label="Fermer" onclick={onfermer}>×</button>
	</div>

	<div class="bloc">
		<span class="titre">Statut</span>
		<div class="pastilles">
			{#each statutsActifs() as s (s.id)}
				<button type="button" class:on={t.statut_id === s.id && !t.demande_client} aria-pressed={t.statut_id === s.id} onclick={() => agir(() => changerStatut(t, s.id))}>{s.nom}</button>
			{/each}
		</div>
	</div>

	{#if aCocher.length}
		<div class="bloc">
			<span class="titre">À cocher</span>
			<ul class="cases">
				{#each aCocher as n (n.id)}
					<li>
						<input type="checkbox" checked={n.coche} aria-label="Fait : {n.texte}" onchange={(ev) => agir(() => cocher(n, /** @type {HTMLInputElement} */ (ev.currentTarget).checked))} />
						<span>{n.texte} <small>· {new Date(`${n.date_suivi}T00:00:00`).toLocaleDateString('fr-FR', { day: '2-digit', month: '2-digit' })}</small></span>
					</li>
				{/each}
			</ul>
		</div>
	{/if}

	{#if cat?.justificatif_obligatoire || fichiers.length}
		<div class="bloc">
			<span class="titre">Justificatif</span>
			{#each fichiers as f (f.id)}
				<button type="button" class="fichier" onclick={() => agir(() => ouvrirFichier(f))}>{f.nom}</button>
			{/each}
			<label class="deposer" class:attention={t.provisoire}>
				<input type="file" onchange={deposer} disabled={envoi} />
				{envoi ? 'Envoi…' : 'Déposer le fichier'}
			</label>
		</div>
	{/if}

	<div class="bloc">
		<span class="titre">Temps</span>
		{#if duree}
			<p class="valeur">{hm(duree)} <span class="sous">forfait</span></p>
		{:else}
			<p class="valeur">{hm(total)}</p>
			{#if !estFaite(t)}
				<button type="button" class="bouton secondaire petit" onclick={() => agir(() => chronoSurTache(t))}>▶ Lancer le chrono</button>
			{/if}
		{/if}
		{#each temps as x (x.id)}
			<StatutTemps t={x} onchange={(c) => majTemps(x, c)} />
		{/each}
	</div>

	<div class="bloc">
		<label for="note-tache" class="titre">Note</label>
		<textarea id="note-tache" rows="2" value={t.note ?? ''} onchange={(e) => agir(() => modifierTache('taches', t.id, { note: e.currentTarget.value.trim() || null }))}></textarea>
	</div>

	<div class="bloc">
		<span class="titre">Liens</span>
		{#if liensTache.length}
			<div><LiensAffiches liste={liensTache} onretirer={(l) => confirm(`Retirer le lien « ${l.nom} » ?`) && agir(() => retirerLien(l))} /></div>
		{/if}
		{#if ajoutLien}
			<AjoutLien
				onajout={async (l) => {
					for (const x of l) await ajouterLien(t.espace_id, { ...x, tache_id: t.id });
					ajoutLien = false;
				}}
				onannuler={() => (ajoutLien = false)}
			/>
		{:else}
			<button type="button" class="lien ajout-lien" onclick={() => (ajoutLien = true)}>+ Lien</button>
		{/if}
	</div>

	{#if clientId && t.entreprise_id}
		<a class="lien-suivi" href="/clients/{clientId}?onglet={t.entreprise_id}&sous=suivi">Notes et messages</a>
	{/if}

	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if !estFaite(t)}
		<button type="button" class="bouton" onclick={() => { const s = statutCle('faite'); if (s) agir(() => changerStatut(t, s.id)); }}>✓ Marquer comme faite</button>
	{/if}
</aside>

<style>
	.cases {
		list-style: none;
		margin: 0;
		padding: 0;
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
	}
	.cases li {
		display: flex;
		gap: 0.6rem;
		align-items: flex-start;
	}
	.cases input {
		width: 1.1rem;
		height: 1.1rem;
		flex: none;
		margin-top: 0.15rem;
	}
	.cases small {
		color: var(--texte-doux);
	}
	.ajout-lien {
		align-self: flex-start;
		font-size: 0.9rem;
	}
	.lien-suivi {
		font-size: 0.9rem;
		color: var(--petrole);
	}
	.panneau {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 1rem;
		box-shadow: -8px 0 26px rgb(3 45 50 / 0.08);
	}
	.tete {
		display: flex;
		justify-content: space-between;
		gap: 0.5rem;
	}
	h2 {
		margin: 0;
		font-size: 1.3rem;
	}
	.sous {
		margin: 0.2rem 0 0;
		color: var(--texte-doux);
		font-size: 0.9rem;
	}
	.fermer {
		font: inherit;
		font-size: 1.5rem;
		line-height: 1;
		width: 2.2rem;
		height: 2.2rem;
		border: 0;
		background: none;
		color: var(--petrole);
		cursor: pointer;
	}
	.bloc {
		display: flex;
		flex-direction: column;
		gap: 0.45rem;
		align-items: flex-start;
	}
	.titre {
		font-weight: 600;
		font-size: 0.9rem;
		margin: 0;
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
	}
	.pastilles button {
		font: inherit;
		font-size: 0.9rem;
		padding: 0.35rem 0.8rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.pastilles button.on {
		background: var(--accent-clair);
		border-color: var(--citron);
		font-weight: 600;
	}
	.fichier {
		font: inherit;
		background: none;
		border: 0;
		padding: 0;
		color: var(--petrole);
		text-decoration: underline;
		cursor: pointer;
	}
	.deposer {
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		margin: 0;
		font-weight: 500;
		padding: 0.45rem 0.85rem;
		border: 1px dashed var(--bord);
		border-radius: var(--rayon-champ);
		cursor: pointer;
	}
	.deposer.attention {
		border-color: var(--corail);
	}
	.deposer input {
		position: absolute;
		width: 1px;
		height: 1px;
		opacity: 0;
	}
	.valeur {
		margin: 0;
		font-family: var(--police-titre);
		font-size: 1.3rem;
	}
	.petit {
		padding: 0.4rem 0.8rem;
		font-size: 0.9rem;
	}
	textarea {
		width: 100%;
	}
</style>
