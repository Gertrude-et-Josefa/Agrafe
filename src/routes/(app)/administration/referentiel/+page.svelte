<script>
	import { goto } from '$app/navigation';
	$effect(() => {
		goto('/administration?onglet=base', { replaceState: true });
	});
</script>
