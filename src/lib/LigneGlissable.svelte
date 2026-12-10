<script module>
	// Une seule ligne ouverte à la fois
	let ouverte = $state({ id: /** @type {string | null} */ (null) });
</script>

<script>
	/**
	 * Ligne de liste : glisser vers la gauche (doigt, souris ou trackpad) fait apparaître « Supprimer ».
	 * Avec `onlu`, un bouton « Lu » apparaît aussi.
	 * @type {{ id: string, onouvrir: () => void, onsupprimer: () => void, onlu?: () => void, children: import('svelte').Snippet }}
	 */
	let { id, onouvrir, onsupprimer, onlu = undefined, children } = $props();

	// svelte-ignore state_referenced_locally
	const LARGEUR = onlu ? 192 : 96;
	let decalage = $state(0);
	let glisse = $state(false);
	let depart = 0;
	let bouge = false;
	let cumulRoulette = 0;
	/** @type {ReturnType<typeof setTimeout> | undefined} */
	let finRoulette;

	let ouvert = $derived(ouverte.id === id);

	$effect(() => {
		if (!glisse) decalage = ouvert ? -LARGEUR : 0;
	});

	/** @param {PointerEvent} e */
	function appui(e) {
		if (e.button !== 0) return;
		depart = e.clientX - decalage;
		bouge = false;
		glisse = true;
	}
	/** @param {PointerEvent} e */
	function deplacement(e) {
		if (!glisse) return;
		const dx = e.clientX - depart;
		if (!bouge && Math.abs(dx - decalage) > 6) {
			bouge = true;
			/** @type {HTMLElement} */ (e.currentTarget).setPointerCapture(e.pointerId);
		}
		if (bouge) decalage = Math.max(-LARGEUR * 1.3, Math.min(0, dx));
	}
	function relache() {
		if (!glisse) return;
		glisse = false;
		if (!bouge) return;
		ouverte.id = decalage < -LARGEUR / 2 ? id : ouverte.id === id ? null : ouverte.id;
		decalage = ouverte.id === id ? -LARGEUR : 0;
	}
	function clic() {
		if (bouge) return;
		if (ouverte.id) {
			ouverte.id = null;
			return;
		}
		onouvrir();
	}
	/** @param {WheelEvent} e  Glissé à deux doigts sur le trackpad */
	function roulette(e) {
		if (Math.abs(e.deltaX) <= Math.abs(e.deltaY)) return;
		e.preventDefault();
		cumulRoulette += e.deltaX;
		clearTimeout(finRoulette);
		finRoulette = setTimeout(() => (cumulRoulette = 0), 250);
		if (cumulRoulette > 40) ouverte.id = id;
		else if (cumulRoulette < -40 && ouvert) ouverte.id = null;
	}
	function supprimer() {
		ouverte.id = null;
		onsupprimer();
	}
	function lu() {
		ouverte.id = null;
		onlu?.();
	}
</script>

<div class="glissable" onwheel={roulette}>
	{#if onlu}<button type="button" class="lu" tabindex={ouvert ? 0 : -1} onclick={lu}>Lu</button>{/if}
	<button type="button" class="supprimer" tabindex={ouvert ? 0 : -1} onclick={supprimer}>Supprimer</button>
	<button
		type="button"
		class="contenu"
		class:anime={!glisse}
		style:transform="translateX({decalage}px)"
		onpointerdown={appui}
		onpointermove={deplacement}
		onpointerup={relache}
		onpointercancel={relache}
		onclick={clic}
	>
		{@render children()}
	</button>
</div>

<style>
	.glissable {
		position: relative;
		overflow: hidden;
		touch-action: pan-y;
	}
	.supprimer {
		position: absolute;
		inset: 0 0 0 auto;
		width: 96px;
		border: 0;
		background: var(--erreur);
		color: #fff;
		font: inherit;
		font-weight: 600;
		cursor: pointer;
	}
	.lu {
		position: absolute;
		inset: 0 96px 0 auto;
		width: 96px;
		border: 0;
		background: var(--citron);
		color: var(--petrole);
		font: inherit;
		font-weight: 600;
		cursor: pointer;
	}
	.contenu {
		position: relative;
		display: block;
		width: 100%;
		text-align: left;
		font: inherit;
		color: inherit;
		background: var(--carte);
		border: 0;
		padding: 0;
		cursor: pointer;
		user-select: none;
	}
	.anime {
		transition: transform 0.18s ease;
	}
</style>
