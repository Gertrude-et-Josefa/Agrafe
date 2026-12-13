/**
 * Trames de déclaration : formulaires PDF à remplir (Référentiel > Trames).
 * Chaque zone du formulaire reçoit une information d'Agrafe, éventuellement
 * pour une ligne donnée (1re cuvée, 2e cuvée…).
 */

export const DECLARATIONS = /** @type {const} */ ([
	['revendication', 'Revendication'],
	['conditionnement', 'Conditionnement'],
	['transaction_vrac', 'Transaction vrac'],
	['repli', 'Repli'],
	['declassement', 'Déclassement'],
	['renonciation', 'Renonciation à une dénomination'],
	['changement_denomination', 'Changement de dénomination'],
	['identification', "Déclaration d'identification"]
]);

/**
 * Informations disponibles. « ligne » : l'information se répète pour chaque produit ou cuvée.
 * « demander » : Agrafe ne la connaît pas, elle est demandée au client.
 * @type {{ cle: string, nom: string, groupe: string, ligne?: boolean, demander?: boolean, coche?: boolean }[]}
 */
export const INFOS = [
	{ cle: 'raison_sociale', nom: 'Raison sociale', groupe: 'Entreprise' },
	{ cle: 'cvi', nom: 'N° CVI / EVV', groupe: 'Entreprise' },
	{ cle: 'siret', nom: 'N° SIRET', groupe: 'Entreprise' },
	{ cle: 'adresse', nom: 'Adresse', groupe: 'Entreprise' },
	{ cle: 'code_postal', nom: 'Code postal', groupe: 'Entreprise' },
	{ cle: 'commune', nom: 'Commune', groupe: 'Entreprise' },
	{ cle: 'telephone', nom: 'Téléphone', groupe: 'Entreprise' },
	{ cle: 'email', nom: 'E-mail', groupe: 'Entreprise' },
	{ cle: 'adresse_entrepot', nom: "Adresse du lieu d'entrepôt", groupe: 'Entreprise', demander: true },
	{ cle: 'fait_a', nom: 'Fait à', groupe: 'Document' },
	{ cle: 'date_jour', nom: 'Date du jour', groupe: 'Document' },
	{ cle: 'appellation', nom: 'Appellation (IGP / AOP)', groupe: 'Ligne', ligne: true },
	{ cle: 'couleur_mention', nom: 'Couleur / mention', groupe: 'Ligne', ligne: true },
	{ cle: 'millesime', nom: 'Millésime', groupe: 'Ligne', ligne: true },
	{ cle: 'code_produit', nom: 'Code produit', groupe: 'Ligne', ligne: true },
	{ cle: 'nom_produit', nom: 'Nom du produit', groupe: 'Ligne', ligne: true },
	{ cle: 'cuvee', nom: 'Cuvée', groupe: 'Ligne', ligne: true },
	{ cle: 'revendicable_hl', nom: 'Volume revendicable (hl)', groupe: 'Ligne', ligne: true },
	{ cle: 'volume_hl', nom: 'Volume (hl)', groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'bouteille', nom: 'Case Bouteille', groupe: 'Ligne', ligne: true, coche: true },
	{ cle: 'bib', nom: 'Case BIB', groupe: 'Ligne', ligne: true, coche: true },
	{ cle: 'type_contenant', nom: 'Type de contenant', groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'cuves', nom: 'N° de cuve(s) ou nombre de fûts', groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'date_operation', nom: "Date de l'opération", groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'lot', nom: 'N° de lot', groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'acheteur', nom: 'Acheteur', groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'siret_acheteur', nom: "N° SIRET de l'acheteur", groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'prix', nom: 'Prix', groupe: 'Ligne', ligne: true, demander: true },
	{ cle: 'hors_territoire', nom: 'Case Expédition hors du territoire national', groupe: 'Document', coche: true, demander: true }
];
export const info = (/** @type {string} */ cle) => INFOS.find((i) => i.cle === cle);

/**
 * Zones d'un formulaire PDF, avec leur place sur la page (pour les montrer sur l'aperçu)
 * @param {ArrayBuffer} octets
 * @returns {Promise<{ nom: string, type: 'texte' | 'case', page: number, x: number, y: number, l: number, h: number, largeurPage: number, hauteurPage: number }[]>}
 */
export async function zonesDuFormulaire(octets) {
	const { PDFDocument, PDFCheckBox } = await import('pdf-lib');
	const doc = await PDFDocument.load(octets, { ignoreEncryption: true });
	const pages = doc.getPages();
	/** @type {any[]} */
	const zones = [];
	for (const champ of doc.getForm().getFields()) {
		for (const w of champ.acroField.getWidgets()) {
			const r = w.getRectangle();
			const refPage = w.P();
			let i = pages.findIndex((p) => p.ref === refPage);
			if (i < 0) i = 0;
			const { width, height } = pages[i].getSize();
			zones.push({
				nom: champ.getName(),
				type: champ instanceof PDFCheckBox ? 'case' : 'texte',
				page: i,
				x: r.x,
				y: height - r.y - r.height,
				l: r.width,
				h: r.height,
				largeurPage: width,
				hauteurPage: height
			});
		}
	}
	// ordre de lecture : de haut en bas, puis de gauche à droite
	return zones.sort((a, b) => a.page - b.page || Math.round(a.y / 6) - Math.round(b.y / 6) || a.x - b.x);
}

/**
 * Remplit le formulaire avec les valeurs données (par nom de zone)
 * @param {ArrayBuffer} octets @param {Record<string, string | boolean>} valeurs
 */
export async function remplirFormulaire(octets, valeurs) {
	const { PDFDocument, PDFCheckBox, PDFTextField } = await import('pdf-lib');
	const doc = await PDFDocument.load(octets, { ignoreEncryption: true });
	const form = doc.getForm();
	for (const [nom, v] of Object.entries(valeurs)) {
		const champ = form.getFieldMaybe(nom);
		if (champ instanceof PDFCheckBox) v ? champ.check() : champ.uncheck();
		else if (champ instanceof PDFTextField) champ.setText(String(v ?? ''));
	}
	return doc.save();
}

/** @param {string} s */
const sansAccent = (s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

/** Intitulé lu près d'une zone → information d'Agrafe */
const MOTS = /** @type {[RegExp, string][]} */ ([
	[/expedition hors|hors du territoire/, 'hors_territoire'],
	[/siret.{0,8}acheteur/, 'siret_acheteur'],
	[/raison sociale|nom de l.operateur/, 'raison_sociale'],
	[/entrepot/, 'adresse_entrepot'],
	[/\bevv\b|\bcvi\b/, 'cvi'],
	[/siret/, 'siret'],
	[/^adresse/, 'adresse'],
	[/^cp\b|code postal/, 'code_postal'],
	[/commune/, 'commune'],
	[/^tel|telephone/, 'telephone'],
	[/mail/, 'email'],
	[/fait a/, 'fait_a'],
	[/^le\b/, 'date_jour'],
	[/igp|aop|appellation/, 'appellation'],
	[/couleur|mention/, 'couleur_mention'],
	[/millesime/, 'millesime'],
	[/volume/, 'volume_hl'],
	[/cuve|futs|contenants/, 'cuves'],
	[/date de|date d.|^date/, 'date_operation'],
	[/\blot\b/, 'lot'],
	[/bouteille/, 'bouteille'],
	[/\bbib/, 'bib'],
	[/acheteur/, 'acheteur'],
	[/prix/, 'prix']
]);

/**
 * Propose une correspondance d'après les intitulés imprimés près de chaque zone
 * (à gauche sur la même ligne, à droite pour une case, ou en tête de colonne).
 * @param {Awaited<ReturnType<typeof zonesDuFormulaire>>} zones
 * @param {{ t: string, x0: number, x1: number, y0: number, y1: number, page: number }[]} textes
 * @returns {{ champ: string, info: string | null, ligne: number | null }[]}
 */
export function proposerCorrespondance(zones, textes) {
	/** @param {string} t */
	const reconnaitre = (t) => MOTS.find(([r]) => r.test(sansAccent(t).replace(/[:.…]+/g, ' ').trim()))?.[1] ?? null;
	const remplissage = /^[\s.…:␣_|-]+$/;
	const nettoyer = (/** @type {string} */ t) => t.replace(/[.…:␣_]+/g, ' ').replace(/\s+/g, ' ').trim();
	const surLigne = (/** @type {any} */ t, /** @type {any} */ z) => t.page === z.page && (t.y0 + t.y1) / 2 > z.y - 4 && (t.y0 + t.y1) / 2 < z.y + z.h + 4;
	const res = zones.map((z) => {
		const voisines = zones.filter((x) => x !== z && x.page === z.page && Math.abs(x.y - z.y) < 5);
		// ligne de tableau : au moins trois zones de texte côte à côte → l'intitulé est en tête de colonne
		const memeColonne = zones.filter((x) => x !== z && x.type === 'texte' && x.page === z.page && Math.abs(x.x - z.x) < 3 && Math.abs(x.l - z.l) < 3 && Math.abs(x.y - z.y) > 5);
		const tableau = z.type === 'texte' && voisines.filter((x) => x.type === 'texte').length >= 2 && memeColonne.length > 0;
		let intitule = '';
		if (z.type === 'case') {
			// mots à droite de la case, tant qu'ils se suivent
			const droite = textes.filter((t) => surLigne(t, z) && !remplissage.test(t.t) && t.x1 > z.x + z.l).sort((a, b) => a.x0 - b.x0);
			/** @type {string[]} */
			const mots = [];
			let bord = z.x + z.l;
			for (const t of droite) {
				if (t.x0 - bord > (mots.length ? 25 : 40) || mots.length >= 6) break;
				mots.push(t.t);
				bord = t.x1;
			}
			intitule = mots.join(' ');
		} else if (!tableau) {
			// textes à gauche, depuis la zone précédente sur la même ligne
			const avant = Math.max(0, ...zones.filter((x) => x.page === z.page && surLigne({ ...x, y0: x.y, y1: x.y + x.h }, z) && x.x + x.l <= z.x + 1).map((x) => x.x + x.l));
			// de droite à gauche, tant que les mots se suivent
			const gauche = textes.filter((t) => surLigne(t, z) && t.x0 < z.x && t.x0 >= avant - 1 && !remplissage.test(t.t)).sort((a, b) => b.x1 - a.x1);
			/** @type {typeof gauche} */
			const suite = [];
			let bord = z.x;
			for (const t of gauche) {
				if (bord - t.x1 > (suite.length ? 25 : 60)) break;
				suite.unshift(t);
				bord = t.x0;
			}
			intitule = nettoyer(suite.map((t) => t.t).join(' '));
		} else {
			const dessus = textes.filter((t) => t.page === z.page && t.y1 <= z.y + 1 && t.x1 > z.x && t.x0 < z.x + z.l && !remplissage.test(t.t)).sort((a, b) => b.y1 - a.y1);
			if (dessus.length) {
				const haut = dessus[0].y1;
				intitule = dessus.filter((t) => haut - t.y1 < 30).sort((a, b) => a.y0 - b.y0 || a.x0 - b.x0).map((t) => t.t).join(' ');
			}
		}
		return { champ: z.nom, info: reconnaitre(intitule), ligne: /** @type {number | null} */ (null), y: z.y, x: z.x };
	});
	// informations répétées par ligne : numérotées de haut en bas
	for (const cle of new Set(res.map((r) => r.info).filter((i) => i && info(i)?.ligne))) {
		res.filter((r) => r.info === cle)
			.sort((a, b) => a.y - b.y || a.x - b.x)
			.forEach((r, i) => (r.ligne = i + 1));
	}
	return res.map(({ champ, info, ligne }) => ({ champ, info, ligne }));
}
