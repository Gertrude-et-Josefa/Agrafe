// Zones de texte : elles grandissent avec leur contenu jusqu'à une hauteur maximale,
// puis une barre de défilement apparaît. Les navigateurs récents le font en CSS
// (field-sizing), les autres passent par ce petit script.

const MAX = 320; // px, au-delà on fait défiler

/** @param {EventTarget | null} el */
function ajuster(el) {
	if (!(el instanceof HTMLTextAreaElement)) return;
	el.style.height = 'auto';
	const h = el.scrollHeight + (el.offsetHeight - el.clientHeight);
	el.style.height = `${Math.min(h, MAX)}px`;
	el.style.overflowY = h > MAX ? 'auto' : 'hidden';
}

export function activerChampsNotes() {
	if (typeof document === 'undefined') return;
	if (typeof CSS !== 'undefined' && CSS.supports('field-sizing', 'content')) return;
	document.addEventListener('input', (e) => ajuster(e.target), true);
	document.addEventListener('focusin', (e) => ajuster(e.target), true);
	// Zones apparues ou remplies par l'application
	let attente = 0;
	new MutationObserver(() => {
		cancelAnimationFrame(attente);
		attente = requestAnimationFrame(() => document.querySelectorAll('textarea').forEach((t) => t.dataset.ajuste !== t.value && ((t.dataset.ajuste = t.value), ajuster(t))));
	}).observe(document.body, { childList: true, subtree: true });
}
