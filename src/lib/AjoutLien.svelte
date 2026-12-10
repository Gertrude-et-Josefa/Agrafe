<script>
	import { messageErreur } from '#lib/erreurs.js';
	import { adresseWeb, nomDepuisAdresse, driveDisponible, choisirDansDrive } from '#lib/liens.svelte.js';

	/**
	 * Ajout d'un lien vers un fichier ou un dossier : adresse collée, ou choix dans Google Drive.
	 * @type {{ onajout: (liens: { nom: string, url: string, source: string, dossier: boolean }[]) => void | Promise<void>, onannuler: () => void }}
	 */
	let { onajout, onannuler } = $props();
	const uid = $props.id();

	let adresse = $state('');
	let nom = $state('');
	let erreur = $state('');
	let attente = $state(false);
	const url = $derived(adresseWeb(adresse));

	async function valider() {
		if (!url) {
			erreur = 'Adresse non reconnue.';
			return;
		}
		const dossier = /\/folders\//.test(url);
		await envoyer([{ nom: nom.trim() || nomDepuisAdresse(url) || url, url, source: /google\.com/.test(url) ? 'drive' : 'lien', dossier }]);
	}

	async function drive() {
		erreur = '';
		try {
			const choisis = await choisirDansDrive();
			if (choisis.length) await envoyer(choisis.map((c) => ({ ...c, source: 'drive' })));
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {{ nom: string, url: string, source: string, dossier: boolean }[]} l */
	async function envoyer(l) {
		attente = true;
		erreur = '';
		try {
			await onajout(l);
			adresse = '';
			nom = '';
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			attente = false;
		}
	}
</script>

<div class="ajout-lien">
	<div class="ligne">
		<label for="{uid}-url" class="visuellement-cache">Lien</label>
		<input id="{uid}-url" type="url" inputmode="url" placeholder="Lien vers le fichier ou le dossier" bind:value={adresse} onkeydown={(e) => e.key === 'Enter' && (e.preventDefault(), valider())} />
		<label for="{uid}-nom" class="visuellement-cache">Nom</label>
		<input id="{uid}-nom" placeholder={url ? nomDepuisAdresse(url) : 'Nom'} bind:value={nom} onkeydown={(e) => e.key === 'Enter' && (e.preventDefault(), valider())} />
	</div>
	<div class="ligne">
		{#if driveDisponible()}
			<button type="button" class="bouton secondaire" onclick={drive} disabled={attente}>Choisir dans Drive</button>
		{/if}
		<span class="espace"></span>
		<button type="button" class="lien" onclick={onannuler}>Annuler</button>
		<button type="button" class="bouton" onclick={valider} disabled={attente || !adresse.trim()}>Ajouter</button>
	</div>
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
</div>

<style>
	.ajout-lien {
		display: flex;
		flex-direction: column;
		gap: 0.5rem;
		padding: 0.75rem;
		border: 1px dashed var(--bord);
		border-radius: var(--rayon-champ);
	}
	.ligne {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.5rem;
	}
	.ligne input {
		flex: 1 1 12rem;
		width: auto;
		min-width: 0;
	}
	.espace {
		flex: 1;
	}
</style>
