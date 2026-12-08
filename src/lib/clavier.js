/**
 * Sur iPhone, le clavier ne s'ouvre que si un champ reçoit le focus pendant le geste de l'utilisateur.
 * On place donc tout de suite le focus dans un champ invisible ; le vrai champ (la description)
 * le reprend ensuite, et le clavier reste ouvert.
 * @returns {() => void} à appeler une fois le vrai champ focalisé
 */
export function ouvrirClavier() {
	const leurre = document.createElement('input');
	leurre.setAttribute('aria-hidden', 'true');
	leurre.tabIndex = -1;
	Object.assign(leurre.style, { position: 'fixed', top: '30%', left: '0', width: '1px', height: '1px', opacity: '0', fontSize: '16px', border: '0', padding: '0' });
	document.body.appendChild(leurre);
	leurre.focus({ preventScroll: true });
	const retirer = () => leurre.remove();
	setTimeout(retirer, 5000);
	return retirer;
}
