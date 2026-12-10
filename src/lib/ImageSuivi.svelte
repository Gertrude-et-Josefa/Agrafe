<script module>
	import { supabase } from '#lib/supabase.js';

	/** @param {any} f */
	export const estImage = (f) => /^image\//.test(f?.type ?? '') || /\.(png|jpe?g|gif|webp|heic|avif)$/i.test(f?.nom ?? '');

	/** Adresses signées déjà obtenues @type {Map<string, { url: string, jusqua: number }>} */
	const cache = new Map();

	/** @param {string} chemin */
	async function adresse(chemin) {
		const c = cache.get(chemin);
		if (c && c.jusqua > Date.now()) return c.url;
		const { data, error } = await supabase.storage.from('fichiers').createSignedUrl(chemin, 3600);
		if (error) throw error;
		cache.set(chemin, { url: data.signedUrl, jusqua: Date.now() + 3500_000 });
		return data.signedUrl;
	}
</script>

<script>
	/** Image jointe à une note, affichée dans la note @type {{ f: any }} */
	let { f } = $props();
	let url = $state('');
	let echec = $state(false);

	$effect(() => {
		const chemin = f.chemin;
		adresse(chemin)
			.then((u) => (url = u))
			.catch(() => (echec = true));
	});
</script>

{#if url}
	<a class="image-note" href={url} target="_blank" rel="noopener" title={f.nom}><img src={url} alt={f.nom} loading="lazy" /></a>
{:else if !echec}
	<span class="image-note attente" aria-hidden="true"></span>
{/if}

<style>
	.image-note {
		display: block;
		margin-top: 0.4rem;
		max-width: min(100%, 360px);
	}
	.image-note img {
		display: block;
		max-width: 100%;
		max-height: 260px;
		border-radius: var(--rayon-champ);
		border: 1px solid var(--bord);
		object-fit: contain;
		background: var(--carte);
	}
	.attente {
		width: 160px;
		height: 100px;
		border-radius: var(--rayon-champ);
		background: var(--gris-bleute);
	}
</style>
