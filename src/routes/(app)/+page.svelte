<script>
	import { goto } from '$app/navigation';
	import { page } from '$app/state';

	// Pas encore de tableau de bord : on ouvre la gestion des temps
	// (en gardant ?appel=1 des anciens raccourcis).
	goto('/temps' + page.url.search, { replaceState: true });
</script>
