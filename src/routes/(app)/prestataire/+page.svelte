<script>
	import { page } from '$app/state';
	import { VERSION } from '#lib/version.js';
	import { chargerBase } from '#lib/base.svelte.js';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import ChampFiche from '#lib/ChampFiche.svelte';
	import SuiviCabinet from './SuiviCabinet.svelte';
	import RechercheEntreprise from '#lib/RechercheEntreprise.svelte';
	import { espaces, chargerEspaces } from '#lib/espace.svelte.js';
	import { activerPackViticole } from '#lib/fiches.svelte.js';

	/** @type {'cabinet' | 'packs' | 'modules' | 'contact' | 'suivi'} */
	let section = $state(page.url.searchParams.get('onglet') === 'suivi' ? 'suivi' : 'cabinet');

	// Demande à Gertrude & Josefa : mise à jour du référentiel, problème, autre
	const OBJETS = ['Mise à jour du référentiel', 'Signaler un problème', 'Autre demande'];
	let objet = $state(OBJETS[0]);
	let demande = $state('');
	function envoyerDemande() {
		const sujet = `Agrafe · ${objet}${cabinet?.nom ? ` · ${cabinet.nom}` : ''}`;
		const corps = `${demande.trim()}\n\n--\nAgrafe version ${VERSION}`;
		window.location.href = `mailto:contact@gertrudeetjosefa.fr?subject=${encodeURIComponent(sujet)}&body=${encodeURIComponent(corps)}`;
	}
	/** @type {any | null} */
	let cabinet = $state(null);
	let erreur = $state('');
	let occupe = $state(false);
	let indisponible = $state(false);

	const MODULES = [
		{ cle: 'dae', nom: 'DAE' },
		{ cle: 'vendanges', nom: 'Déclaration de vendanges' },
		{ cle: 'stock', nom: 'Stock' },
		{ cle: 'equipe', nom: 'Équipe' },
		{ cle: 'whatsapp', nom: 'WhatsApp automatique' }
	];
	const CHAMPS = [
		{ id: 'nom', nom: 'Nom du cabinet', type: 'texte' },
		{ id: 'siret', nom: 'SIRET', type: 'texte' },
		{ id: 'tva', nom: 'N° TVA', type: 'texte' },
		{ id: 'telephone', nom: 'Téléphone', type: 'telephone' },
		{ id: 'email', nom: 'E-mail', type: 'email' },
		{ id: 'site_web', nom: 'Site web', type: 'lien' },
		{ id: 'adresse', nom: 'Adresse', type: 'adresse' }
	];

	$effect(() => {
		const id = espaces.actifId;
		if (!id) return;
		supabase
			.from('espaces')
			.select('*')
			.eq('id', id)
			.single()
			.then(({ data, error }) => {
				if (error) erreur = messageErreur(error);
				cabinet = data;
				indisponible = !!data && !('modules' in data);
			});
	});

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		occupe = true;
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			occupe = false;
		}
	}

	/** @param {string} colonne @param {any} v */
	function maj(colonne, v) {
		if (!cabinet || (colonne === 'nom' && !String(v).trim())) return;
		agir(async () => {
			const valeur = v === '' ? null : v;
			const { error } = await supabase.from('espaces').update({ [colonne]: valeur }).eq('id', cabinet.id);
			if (error) throw error;
			cabinet[colonne] = valeur;
			if (colonne === 'nom') await chargerEspaces();
		});
	}

	/** Annuaire : complète les champs vides du cabinet @param {any} infos */
	function completer(infos) {
		/** @type {Record<string, any>} */
		const v = {};
		if (!cabinet.siret && infos.siret) v.siret = infos.siret;
		if (!cabinet.tva && infos.tva) v.tva = infos.tva;
		if (!cabinet.adresse && infos.adresse) v.adresse = infos.adresse;
		if (!Object.keys(v).length) return;
		agir(async () => {
			const { error } = await supabase.from('espaces').update(v).eq('id', cabinet.id);
			if (error) throw error;
			Object.assign(cabinet, v);
		});
	}

	/** @param {boolean} actif */
	function basculerViticole(actif) {
		agir(async () => {
			await activerPackViticole(actif);
			await chargerEspaces();
			if (espaces.actifId) await chargerBase(espaces.actifId).catch(() => {});
			cabinet.pack = actif ? 'viticole' : null;
		});
	}

	/** @param {string} cle @param {boolean} actif */
	function basculerModule(cle, actif) {
		const modules = actif ? [...new Set([...(cabinet.modules ?? []), cle])] : (cabinet.modules ?? []).filter((/** @type {string} */ x) => x !== cle);
		agir(async () => {
			const { error } = await supabase.from('espaces').update({ modules }).eq('id', cabinet.id);
			if (error) throw error;
			cabinet.modules = modules;
		});
	}
</script>

<h1>Espace prestataire</h1>

<div class="mise-en-page">
	<nav aria-label="Espace prestataire">
		<button aria-current={section === 'cabinet' ? 'page' : undefined} onclick={() => (section = 'cabinet')}>Mon cabinet</button>
		<button aria-current={section === 'packs' ? 'page' : undefined} onclick={() => (section = 'packs')}>Packs</button>
		<button aria-current={section === 'modules' ? 'page' : undefined} onclick={() => (section = 'modules')}>Modules</button>
		<button aria-current={section === 'suivi' ? 'page' : undefined} onclick={() => (section = 'suivi')}>Suivi</button>
		<button aria-current={section === 'contact' ? 'page' : undefined} onclick={() => (section = 'contact')}>Nous contacter</button>
	</nav>

	<div class="contenu">
		{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
		{#if section === 'suivi'}
			<SuiviCabinet espaceId={espaces.actifId} />
		{:else if section === 'contact'}
			<section class="carte">
				<h2>Nous contacter</h2>
				<form onsubmit={(e) => (e.preventDefault(), envoyerDemande())}>
					<label for="ct-objet">Objet</label>
					<select id="ct-objet" bind:value={objet}>
						{#each OBJETS as o (o)}<option value={o}>{o}</option>{/each}
					</select>
					<label for="ct-message">Message</label>
					<textarea id="ct-message" rows="6" bind:value={demande}></textarea>
					<div class="pied-contact">
						<button class="bouton" type="submit" disabled={!demande.trim()}>Envoyer</button>
					</div>
				</form>
			</section>
		{:else if indisponible}
			<p class="message erreur">Espace prestataire : la base n'est pas encore à jour (migration 10 à passer dans Supabase).</p>
		{:else if cabinet}
			{#if section === 'cabinet'}
				<section class="carte">
					<h2>Mon cabinet</h2>
					<RechercheEntreprise onchoix={completer} />
					<div class="deux">
						{#each CHAMPS as c (c.id)}
							<div class:large={c.type === 'adresse'}>
								<ChampFiche champ={c} valeur={cabinet[c.id]} onsave={(v) => maj(c.id, v)} />
							</div>
						{/each}
					</div>
				</section>
			{:else if section === 'packs'}
				<section class="carte">
					<h2>Packs</h2>
					<label class="interrupteur">
						<input type="checkbox" checked={cabinet.pack === 'viticole'} disabled={occupe} onchange={(e) => basculerViticole(e.currentTarget.checked)} />
						<span>Pack viticole</span>
					</label>
				</section>
			{:else}
				<section class="carte">
					<h2>Modules</h2>
					{#each MODULES as m (m.cle)}
						<label class="interrupteur">
							<input type="checkbox" checked={(cabinet.modules ?? []).includes(m.cle)} disabled={occupe} onchange={(e) => basculerModule(m.cle, e.currentTarget.checked)} />
							<span>{m.nom}</span>
						</label>
					{/each}
				</section>
			{/if}
		{/if}
	</div>
</div>

<style>
	h1 {
		margin: 0 0 1rem;
	}
	.mise-en-page {
		display: flex;
		flex-wrap: wrap;
		gap: 1.5rem;
		align-items: flex-start;
	}
	textarea {
		width: 100%;
		box-sizing: border-box;
	}
	.pied-contact {
		display: flex;
		justify-content: flex-end;
		margin-top: 0.75rem;
	}
	nav {
		flex: 1 1 200px;
		max-width: 240px;
		display: flex;
		flex-direction: column;
		gap: 0.25rem;
	}
	nav button {
		font: inherit;
		text-align: left;
		padding: 0.55rem 0.75rem;
		border: 1px solid transparent;
		border-radius: var(--rayon-champ);
		background: none;
		color: var(--petrole);
		cursor: pointer;
	}
	nav [aria-current='page'] {
		background: var(--carte);
		border-color: var(--citron);
		font-weight: 600;
	}
	.contenu {
		flex: 999 1 480px;
		min-width: 0;
	}
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1.25rem;
		display: flex;
		flex-direction: column;
		gap: 0.9rem;
		max-width: 720px;
	}
	h2 {
		margin: 0;
		font-size: 1.2rem;
	}
	.deux {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 220px), 1fr));
		gap: 0.9rem 1rem;
	}
	.large {
		grid-column: 1 / -1;
	}
	.interrupteur {
		display: flex;
		align-items: center;
		gap: 0.6rem;
		font-weight: 500;
		margin: 0;
	}
	@media (max-width: 700px) {
		nav {
			max-width: none;
			flex-direction: row;
			flex-wrap: wrap;
		}
	}
</style>
