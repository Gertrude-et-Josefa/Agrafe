<script>
	/** Coche glissante @type {{ checked: boolean, libelle: string, onchange?: (v: boolean) => void }} */
	let { checked = $bindable(false), libelle, onchange = undefined } = $props();
</script>

<button
	type="button"
	class="interrupteur"
	role="switch"
	aria-checked={checked}
	onclick={() => {
		checked = !checked;
		onchange?.(checked);
	}}
>
	<span class="glissiere"><span class="rond"></span></span>
	<span>{libelle}</span>
</button>

<style>
	.interrupteur {
		display: inline-flex;
		align-items: center;
		gap: 0.5rem;
		font: inherit;
		background: none;
		border: 0;
		padding: 0;
		cursor: pointer;
		color: var(--texte);
		align-self: flex-start;
	}
	.glissiere {
		position: relative;
		flex: none;
		width: 2.1rem;
		height: 1.2rem;
		border-radius: 999px;
		background: var(--gris-bleute);
		border: 1px solid var(--bord);
		transition: background 0.15s ease;
	}
	.rond {
		position: absolute;
		top: 2px;
		left: 2px;
		width: calc(1.2rem - 6px);
		height: calc(1.2rem - 6px);
		border-radius: 50%;
		background: #fff;
		box-shadow: 0 1px 2px rgb(0 0 0 / 0.25);
		transition: transform 0.15s ease;
	}
	.interrupteur[aria-checked='true'] .glissiere {
		background: var(--citron);
		border-color: var(--petrole);
	}
	.interrupteur[aria-checked='true'] .rond {
		transform: translateX(0.9rem);
	}
</style>
