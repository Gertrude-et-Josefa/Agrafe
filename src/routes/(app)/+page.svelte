<script>
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';
	import { page } from '$app/state';

	// Page d'accueil ; les anciens raccourcis (?appel=1…) ouvrent toujours la gestion des temps
	onMount(() => {
		goto(page.url.search ? '/temps' + page.url.search : '/accueil', { replaceState: true });
	});
</script>
