import JSZip from 'jszip';

/**
 * Lit un classeur Excel (.xlsx) dans le navigateur, sans bibliothèque dédiée :
 * renvoie chaque feuille sous forme de lignes (tableaux de textes).
 * @param {File | Blob | ArrayBuffer} fichier
 * @returns {Promise<Record<string, string[][]>>}
 */
export async function lireExcel(fichier) {
	const zip = await JSZip.loadAsync(fichier);
	const lire = async (/** @type {string} */ chemin) => {
		const f = zip.file(chemin);
		return f ? new DOMParser().parseFromString(await f.async('string'), 'application/xml') : null;
	};
	const classeur = await lire('xl/workbook.xml');
	const liens = await lire('xl/_rels/workbook.xml.rels');
	if (!classeur || !liens) throw new Error("Ce fichier n'est pas un classeur Excel (.xlsx).");

	// Textes partagés
	/** @type {string[]} */
	const textes = [];
	const partages = await lire('xl/sharedStrings.xml');
	if (partages) {
		for (const si of partages.getElementsByTagName('si')) {
			textes.push([...si.getElementsByTagName('t')].map((t) => t.textContent ?? '').join(''));
		}
	}

	/** @type {Record<string, string>} */
	const cibles = {};
	for (const r of liens.getElementsByTagName('Relationship')) {
		cibles[r.getAttribute('Id') ?? ''] = r.getAttribute('Target') ?? '';
	}

	/** @type {Record<string, string[][]>} */
	const feuilles = {};
	for (const s of classeur.getElementsByTagName('sheet')) {
		const nom = s.getAttribute('name') ?? '';
		const rid = s.getAttribute('r:id') ?? s.getAttributeNS('http://schemas.openxmlformats.org/officeDocument/2006/relationships', 'id') ?? '';
		let cible = cibles[rid] ?? '';
		cible = cible.startsWith('/') ? cible.slice(1) : 'xl/' + cible.replace(/^\.\//, '');
		const doc = await lire(cible);
		if (!doc) continue;
		/** @type {string[][]} */
		const lignes = [];
		for (const row of doc.getElementsByTagName('row')) {
			/** @type {string[]} */
			const ligne = [];
			for (const c of row.getElementsByTagName('c')) {
				const ref = c.getAttribute('r') ?? '';
				const col = colonne(ref.replace(/\d+$/, ''));
				const t = c.getAttribute('t');
				let v = '';
				if (t === 'inlineStr') v = [...c.getElementsByTagName('t')].map((x) => x.textContent ?? '').join('');
				else {
					const brut = c.getElementsByTagName('v')[0]?.textContent ?? '';
					v = t === 's' ? (textes[Number(brut)] ?? '') : brut;
				}
				// Nombres entiers écrits « 22042190.0 » ou « 2.204219E7 » : remis en entier
				if (t !== 's' && t !== 'inlineStr' && t !== 'str' && /^-?\d+(\.\d+)?(E[+-]?\d+)?$/i.test(v)) {
					const n = Number(v);
					if (Number.isInteger(n)) v = String(n);
				}
				while (ligne.length < col) ligne.push('');
				ligne[col] = v;
			}
			lignes[Number(row.getAttribute('r') ?? lignes.length + 1) - 1] = ligne;
		}
		feuilles[nom] = Array.from(lignes, (l) => l ?? []);
	}
	return feuilles;
}

/** « A » → 0, « AB » → 27 @param {string} lettres */
function colonne(lettres) {
	let n = 0;
	for (const ch of lettres) n = n * 26 + (ch.charCodeAt(0) - 64);
	return n - 1;
}
