<script>
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';

	// Adresse courte pour les raccourcis : /chrono démarre le chrono
	onMount(() => {
		goto('/temps?chrono=1', { replaceState: true });
	});
</script>
