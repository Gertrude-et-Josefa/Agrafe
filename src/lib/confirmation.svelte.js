// Fenêtre de confirmation aux couleurs d'Agrafe (remplace la boîte du navigateur)

export const confirmation = $state({
	/** @type {{ message: string, bouton: string, danger: boolean, repondre: (oui: boolean) => void } | null} */
	ouverte: null
});

/**
 * Pose la question et attend la réponse.
 * @param {string} message
 * @param {{ bouton?: string, danger?: boolean }} [options]
 * @returns {Promise<boolean>}
 */
export function confirmer(message, options = {}) {
	const verbe = message.match(/^(Supprimer|Archiver|Retirer|Mettre)/)?.[1];
	const bouton = options.bouton ?? (verbe === 'Mettre' ? 'Mettre à la corbeille' : (verbe ?? 'Confirmer'));
	const danger = options.danger ?? (verbe === 'Supprimer' || verbe === 'Mettre');
	return new Promise((ok) => {
		confirmation.ouverte?.repondre(false);
		confirmation.ouverte = {
			message,
			bouton,
			danger,
			repondre: (oui) => {
				confirmation.ouverte = null;
				ok(oui);
			}
		};
	});
}
