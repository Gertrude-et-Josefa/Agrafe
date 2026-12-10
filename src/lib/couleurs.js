/** Nombre de couleurs clients définies dans les réglages visuels (--client-1 à --client-N) */
const NOMBRE = 8;

/**
 * Couleur fixe d'un client : tirée de son identifiant, elle ne change jamais.
 * @param {string | null | undefined} id
 */
export function couleurClient(id) {
	if (!id) return 'var(--gris-bleute)';
	let h = 2166136261;
	for (let i = 0; i < id.length; i++) h = Math.imul(h ^ id.charCodeAt(i), 16777619);
	return `var(--client-${((h >>> 0) % NOMBRE) + 1})`;
}

const FORMES = /^(sarl|sas|sasu|sa|sci|scea|earl|gaec|gfa|gfv|eurl|sca|sicav|snc|ei|eirl)$/i;

/** Initiales (deux au plus), sans la forme juridique ni les petits mots @param {string | null | undefined} nom */
export function initiales(nom) {
	const mots = (nom ?? '').split(/[\s'’-]+/).filter((m) => /\p{L}/u.test(m[0] ?? ''));
	const utiles = mots.filter((m) => !FORMES.test(m));
	const base = utiles.length ? utiles : mots;
	const majuscules = base.filter((m) => /\p{Lu}/u.test(m[0]));
	return (majuscules.length ? majuscules : base)
		.slice(0, 2)
		.map((m) => m[0])
		.join('')
		.toUpperCase();
}
