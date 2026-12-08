<script>
	import { page } from '$app/state';

	/** @type {{children: import('svelte').Snippet}} */
	let { children } = $props();

	const SOUS_MENU = [
		{ href: '/temps', libelle: 'Chrono' },
		{ href: '/temps/rapport', libelle: 'Rapport' },
		{ href: '/temps/reglages', libelle: 'Réglages des temps' }
	];
</script>

<nav class="sous-menu" aria-label="Gestion des temps">
	{#each SOUS_MENU as m (m.href)}
		<a href={m.href} aria-current={page.url.pathname === m.href ? 'page' : undefined}>{m.libelle}</a>
	{/each}
</nav>

{@render children()}

<style>
	.sous-menu {
		display: flex;
		gap: 0.4rem;
		flex-wrap: wrap;
		margin-bottom: 1.25rem;
	}
	.sous-menu a {
		padding: 0.35rem 0.85rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		color: var(--texte-doux);
		text-decoration: none;
		font-size: 0.95rem;
	}
	.sous-menu a[aria-current='page'] {
		color: var(--petrole);
		background: var(--accent-clair);
		border-color: var(--petrole);
		font-weight: 600;
	}
	@media print {
		.sous-menu {
			display: none;
		}
	}
</style>
