/**
 * Relevé de temps en PDF, fabriqué dans l'appli.
 * Sert là où l'impression du navigateur n'existe pas (appli installée sur iPhone ou iPad).
 * Même contenu que la version imprimée : en-tête, heures, par client, détail, mention de l'éditeur, pagination.
 */

/** @type {[number, number, number]} */
const PETROLE = [3, 45, 50];
/** @type {[number, number, number]} */
const DOUX = [90, 100, 102];
/** @type {[number, number, number]} */
const TRAIT = [205, 210, 208];

/** @param {string} url @returns {Promise<{ data: string, w: number, h: number } | null>} */
async function image(url) {
	try {
		const r = await fetch(url);
		const blob = await r.blob();
		const data = await new Promise((ok, ko) => {
			const f = new FileReader();
			f.onload = () => ok(String(f.result));
			f.onerror = ko;
			f.readAsDataURL(blob);
		});
		const dim = await new Promise((ok) => {
			const i = new Image();
			i.onload = () => ok({ w: i.naturalWidth, h: i.naturalHeight });
			i.onerror = () => ok({ w: 1, h: 1 });
			i.src = data;
		});
		return { data, ...dim };
	} catch {
		return null;
	}
}

/**
 * @param {{
 *   emetteur: string, titre: string, sousTitre: string, periode: string,
 *   heures: [string, string][],
 *   parClient: { entetes: string[], lignes: string[][] } | null,
 *   detail: { entetes: string[], lignes: (string | { note: string, etiquettes: string })[][], total: string, colonneDuree: number },
 *   nomFichier: string
 * }} r
 * @returns {Promise<File>}
 */
export async function fabriquerPdf(r) {
	const [{ jsPDF }, { default: autoTable }] = await Promise.all([import('jspdf'), import('jspdf-autotable')]);
	const doc = new jsPDF({ unit: 'mm', format: 'a4' });
	const marge = 12;
	const largeur = doc.internal.pageSize.getWidth();
	const hauteur = doc.internal.pageSize.getHeight();
	let y = marge + 2;

	doc.setFont('helvetica', 'normal');
	doc.setFontSize(9);
	doc.setTextColor(...DOUX);
	if (r.emetteur) doc.text(r.emetteur, marge, y);
	y += 7;
	doc.setFont('helvetica', 'bold');
	doc.setFontSize(18);
	doc.setTextColor(...PETROLE);
	doc.text('Relevé de temps', marge, y);
	y += 6;
	doc.setFont('helvetica', 'normal');
	doc.setFontSize(10.5);
	doc.setTextColor(20, 30, 32);
	if (r.sousTitre) {
		doc.text(r.sousTitre, marge, y);
		y += 5;
	}
	doc.text(r.periode, marge, y);
	y += 7;

	// Heures
	doc.setFontSize(10);
	let x = marge;
	for (const [libelle, valeur] of r.heures) {
		doc.setFont('helvetica', 'normal');
		doc.setTextColor(...DOUX);
		doc.text(`${libelle} `, x, y);
		x += doc.getTextWidth(`${libelle} `);
		doc.setFont('helvetica', 'bold');
		doc.setTextColor(...PETROLE);
		doc.text(valeur, x, y);
		x += doc.getTextWidth(valeur) + 8;
	}
	y += 6;

	/** @type {any} */
	const style = {
		theme: /** @type {const} */ ('plain'),
		margin: { left: marge, right: marge, bottom: 18 },
		styles: { font: 'helvetica', fontSize: 8.5, cellPadding: 1.6, textColor: [20, 30, 32], lineColor: TRAIT, lineWidth: { bottom: 0.2 } },
		headStyles: { fontStyle: /** @type {const} */ ('bold'), textColor: PETROLE, lineWidth: { bottom: 0.4 }, lineColor: PETROLE }
	};

	if (r.parClient) {
		doc.setFont('helvetica', 'bold');
		doc.setFontSize(11);
		doc.setTextColor(...PETROLE);
		doc.text('Par client', marge, y + 2);
		autoTable(doc, { ...style, startY: y + 4, head: [r.parClient.entetes], body: r.parClient.lignes });
		// @ts-ignore
		y = doc.lastAutoTable.finalY + 6;
	}

	doc.setFont('helvetica', 'bold');
	doc.setFontSize(11);
	doc.setTextColor(...PETROLE);
	doc.text('Détail des temps', marge, y + 2);
	const nbCol = r.detail.entetes.length;
	// Description : la note en texte normal, les étiquettes dessous en italique et plus clair
	const colDesc = r.detail.entetes.indexOf('Description');
	/** @type {string[]} */
	const etiquettesParLigne = [];
	const corps = r.detail.lignes.map((ligne, i) =>
		ligne.map((v) => {
			if (typeof v === 'string') return v;
			etiquettesParLigne[i] = v.etiquettes;
			return [v.note, v.etiquettes].filter(Boolean).join('\n');
		})
	);
	const ETIQ = /** @type {[number, number, number]} */ ([138, 148, 150]);
	const pied = Array(nbCol).fill('');
	pied[0] = 'Total réalisé';
	pied[r.detail.colonneDuree] = r.detail.total;
	autoTable(doc, {
		...style,
		startY: y + 4,
		head: [r.detail.entetes],
		body: corps,
		willDrawCell: (/** @type {any} */ d) => {
			const etiq = d.section === 'body' && d.column.index === colDesc ? etiquettesParLigne[d.row.index] : '';
			if (!etiq) return;
			doc.setFont('helvetica', 'normal');
			doc.setFontSize(d.cell.styles.fontSize);
			const n = doc.splitTextToSize(etiq, d.cell.width - d.cell.padding('horizontal')).length;
			d.cell._etiq = { lignes: d.cell.text.slice(-n), debut: d.cell.text.length - n };
			d.cell.text = d.cell.text.slice(0, -n);
		},
		didDrawCell: (/** @type {any} */ d) => {
			const e = d.cell._etiq;
			if (!e) return;
			const pas = (d.cell.styles.fontSize * doc.getLineHeightFactor()) / doc.internal.scaleFactor;
			const y0 = d.cell.y + d.cell.padding('top') + pas * e.debut + d.cell.styles.fontSize / doc.internal.scaleFactor * 0.8;
			doc.setFont('helvetica', 'italic');
			doc.setFontSize(d.cell.styles.fontSize - 0.5);
			doc.setTextColor(...ETIQ);
			e.lignes.forEach((/** @type {string} */ l, /** @type {number} */ k) => doc.text(l, d.cell.x + d.cell.padding('left'), y0 + pas * k));
			doc.setFont('helvetica', 'normal');
		},
		foot: [pied],
		showFoot: 'lastPage',
		footStyles: /** @type {any} */ ({ fontStyle: 'bold', textColor: PETROLE, lineWidth: { top: 0.4 }, lineColor: PETROLE }),
		columnStyles: { 0: { cellWidth: 19 }, 1: { cellWidth: 21 }, [r.detail.colonneDuree]: { cellWidth: 25, halign: 'right' } },
		rowPageBreak: 'avoid'
	});

	// Pied de chaque page : mention de l'éditeur, et pagination s'il y a plusieurs pages
	const logo = await image('/marque/logo-horizontal.png');
	const pages = doc.getNumberOfPages();
	for (let p = 1; p <= pages; p++) {
		doc.setPage(p);
		const yb = hauteur - 8;
		doc.setFont('helvetica', 'normal');
		doc.setFontSize(7.5);
		doc.setTextColor(...DOUX);
		let xb = marge;
		doc.text('Application ', xb, yb);
		xb += doc.getTextWidth('Application ');
		if (logo) {
			const h = 3.2;
			const w = (logo.w / logo.h) * h;
			doc.addImage(logo.data, 'PNG', xb, yb - h + 0.6, w, h);
			xb += w + 1;
		} else {
			doc.text('Agrafe ', xb, yb);
			xb += doc.getTextWidth('Agrafe ');
		}
		doc.text('créée et éditée par Gertrude & Josefa', xb, yb);
		if (pages > 1) doc.text(`Page ${p}/${pages}`, largeur - marge, yb, { align: 'right' });
	}

	const blob = doc.output('blob');
	return new File([blob], r.nomFichier, { type: 'application/pdf' });
}

/** Appli installée sur iPhone ou iPad, ou Safari mobile : l'impression du navigateur n'y fait pas un PDF */
export function sansImpression() {
	if (typeof navigator === 'undefined') return false;
	const ios = /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
	return ios;
}

/** Remet le fichier : partage (Enregistrer dans Fichiers, Mail…) si possible, sinon téléchargement. @param {File} fichier */
export async function remettre(fichier) {
	if (navigator.canShare?.({ files: [fichier] })) {
		try {
			await navigator.share({ files: [fichier], title: fichier.name });
			return;
		} catch (e) {
			if (/** @type {any} */ (e)?.name === 'AbortError') return;
		}
	}
	const url = URL.createObjectURL(fichier);
	const a = document.createElement('a');
	a.href = url;
	a.download = fichier.name;
	document.body.appendChild(a);
	a.click();
	a.remove();
	setTimeout(() => URL.revokeObjectURL(url), 60000);
}
