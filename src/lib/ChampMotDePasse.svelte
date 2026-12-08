<script>
	/** @type {{ valeur: string, label?: string, id: string, autocomplete?: import('svelte/elements').FullAutoFill }} */
	let { valeur = $bindable(), label = 'Mot de passe', id, autocomplete = 'current-password' } = $props();
	let visible = $state(false);
</script>

<label for={id}>{label}</label>
<div class="mdp">
	<input
		{id}
		type={visible ? 'text' : 'password'}
		bind:value={valeur}
		{autocomplete}
		required
		minlength="8"
	/>
	<button
		type="button"
		class="oeil"
		onclick={() => (visible = !visible)}
		aria-pressed={visible}
	>
		{visible ? 'Masquer' : 'Afficher'}
	</button>
</div>

<style>
	.mdp {
		position: relative;
	}
	.mdp input {
		padding-right: 5.5rem;
	}
	.oeil {
		position: absolute;
		right: 0.25rem;
		top: 50%;
		transform: translateY(-50%);
		background: none;
		border: 0;
		padding: 0.4rem 0.6rem;
		cursor: pointer;
		font: inherit;
		font-size: 0.9rem;
		font-weight: 600;
		color: var(--petrole);
	}
</style>
