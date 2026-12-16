/**
 * Lecture d'une déclaration de récolte (PDF douane, capture d'écran ou CSV).
 * Le PDF et les images sont ramenés à une liste de morceaux de texte positionnés,
 * puis lus colonne par colonne : pages « Produits déclarés » et « Tableau récapitulatif ».
 * Le résultat est toujours relu et validé avant import.
 */

/** @typedef {{ t: string, x0: number, x1: number, y0: number, y1: number }} Mot */
/**
 * @typedef {{ code: string, nom: string, mention: string, zone: string, surface: number | null, recolte: number | null,
 *   vendus: number | null, cave: number | null, bailleur: number | null, particuliere: number | null, vinification: number | null, revendicable: number | null }} ProduitLu
 */

const CODE = /^[0-9][A-Z][0-9]{3}[A-Z0-9]{0,4}$/;
const SUFFIXE = /^[A-Z0-9]{1,3}$/;
const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

/** « 003 ha 02 a 25 ca » → 3.0225 @param {string} s */
export function lireSurface(s) {
	const m = s.replace(/[oO]/g, '0').match(/(\d+)\s*ha\s*(\d+)\s*a\s*(\d+)\s*ca/i);
	return m ? Math.round((Number(m[1]) + Number(m[2]) / 100 + Number(m[3]) / 10000) * 10000) / 10000 : null;
}

/** « 247 Hl 04 » → 247.04 (tolère les confusions l / I / 1 de la lecture d'image) @param {string} s */
export function lireVolume(s) {
	const t = s.replace(/\s+/g, ' ').trim();
	if (!t || /^[-–.]+$/.test(t)) return null;
	const m = t.match(/(\d[\d ]*?)\s*[hH][lI1|i]?\s*(\d{2})(?!\d)/);
	if (m) return Number(m[1].replace(/ /g, '')) + Number(m[2]) / 100;
	const n = t.match(/^(\d[\d ]*)(?:[.,](\d+))?$/);
	return n ? Number(`${n[1].replace(/ /g, '')}.${n[2] ?? 0}`) : null;
}

/** Code produit lu (corrige « Al » en « AI », espaces) @param {string} s */
function normaliserCode(s) {
	const [base, ...reste] = s.trim().split(/\s+/);
	const suffixe = reste.join('').replace(/l/g, 'I').replace(/o/g, '0').toUpperCase();
	const b = base.toUpperCase().replace(/^(\d)([A-Z])O/, '$1$20');
	return suffixe ? `${b} ${suffixe}` : b;
}

/** Regroupe les morceaux en lignes, puis en blocs séparés par un vrai blanc @param {Mot[]} mots */
function lignes(mots) {
	const tri = [...mots].filter((m) => m.t.trim()).sort((a, b) => (a.y0 + a.y1) / 2 - (b.y0 + b.y1) / 2);
	const h = mediane(tri.map((m) => m.y1 - m.y0)) || 10;
	/** @type {{ y: number, h: number, mots: Mot[] }[]} */
	const res = [];
	for (const m of tri) {
		const y = (m.y0 + m.y1) / 2;
		const l = res.find((x) => Math.abs(x.y - y) < h * 0.55);
		if (l) l.mots.push(m);
		else res.push({ y, h, mots: [m] });
	}
	for (const l of res) {
		l.mots.sort((a, b) => a.x0 - b.x0);
		// morceaux proches : un seul bloc (« 003 ha 02 a 25 ca »)
		/** @type {Mot[]} */
		const blocs = [];
		for (const m of l.mots) {
			const p = blocs.at(-1);
			if (p && m.x0 - p.x1 < h * 0.9) blocs[blocs.length - 1] = { t: `${p.t} ${m.t}`, x0: p.x0, x1: Math.max(p.x1, m.x1), y0: Math.min(p.y0, m.y0), y1: Math.max(p.y1, m.y1) };
			else blocs.push({ ...m });
		}
		l.mots = blocs;
	}
	return res.sort((a, b) => a.y - b.y);
}

/** @param {number[]} v */
function mediane(v) {
	if (!v.length) return 0;
	const s = [...v].sort((a, b) => a - b);
	return s[Math.floor(s.length / 2)];
}
const centre = (/** @type {Mot} */ m) => (m.x0 + m.x1) / 2;
/** @param {number[]} centres @param {Mot} m */
const plusProche = (centres, m) => centres.reduce((best, c, i) => (Math.abs(c - centre(m)) < Math.abs(centres[best] - centre(m)) ? i : best), 0);

/** Découpe un bloc « 3R664 AI 3R664 BZ » en codes distincts @param {string} t */
function codesDans(t) {
	const jetons = t.replace(/[|]/g, ' ').split(/\s+/).filter(Boolean);
	/** @type {string[]} */
	const res = [];
	for (let i = 0; i < jetons.length; i++) {
		const j = jetons[i].toUpperCase().replace(/^(\d)([A-Z])O/, '$1$20');
		if (!CODE.test(j)) continue;
		const suiv = jetons[i + 1];
		if (suiv && SUFFIXE.test(suiv.replace(/l/g, 'I')) && !CODE.test(suiv.toUpperCase())) {
			res.push(normaliserCode(`${j} ${suiv}`));
			i++;
		} else res.push(normaliserCode(j));
	}
	return res;
}

/**
 * @param {Mot[][]} pages morceaux de texte de chaque page (coordonnées : y vers le bas)
 * @returns {{ millesime: number | null, cvi: string, siret: string, raison: string, numero: string, produits: ProduitLu[] }}
 */
export function analyserDeclaration(pages) {
	/** @type {Map<string, ProduitLu>} */
	const produits = new Map();
	/** @param {string} code @returns {ProduitLu} */
	const vide = (code) => ({ code, nom: '', mention: '', zone: '', surface: null, recolte: null, vendus: null, cave: null, bailleur: null, particuliere: null, vinification: null, revendicable: null });
	/** @param {string} code */
	const produit = (code) => {
		let p = produits.get(code);
		if (!p) {
			p = vide(code);
			produits.set(code, p);
		}
		return p;
	};
	let millesime = /** @type {number | null} */ (null);
	let cvi = '';
	let siret = '';
	let raison = '';
	let numero = '';

	for (const mots of pages) {
		const ls = lignes(mots);
		const texte = ls.map((l) => l.mots.map((m) => m.t).join(' ')).join('\n');
		millesime ??= Number(texte.match(/(?:vins|vendanges)\s+(20\d\d)\s*[-–]\s*20\d\d/i)?.[1]) || null;
		cvi ||= texte.match(/CVI\s*:?\s*(\d{10})/i)?.[1] ?? '';
		siret ||= texte.match(/SIRET\s*:?\s*(\d{14})/i)?.[1] ?? '';
		numero ||= texte.match(/num[ée]ro\s+([0-9A-Z]{10,})/i)?.[1] ?? '';
		raison ||= texte.match(/^\s*par\s+(.+?)\s*$/im)?.[1]?.replace(/\s+(DOUANES|&|INDIRECTS).*$/i, '') ?? '';
		raison ||= texte.match(/\bpour\s+(.+?)\s+N°\s*CVI/i)?.[1] ?? '';

		const iCode = ls.findIndex((l) => l.mots.some((m) => /code\s+produit/i.test(m.t)));
		if (iCode < 0) continue;
		const recap = /r[ée]capitulatif/i.test(sansAccent(texte));

		if (!recap) {
			// ---- Pages « Produits déclarés » : une colonne par produit
			const lCode = ls[iCode];
			const etiquette = lCode.mots.find((m) => /code\s+produit/i.test(m.t));
			const blocsCodes = lCode.mots.filter((x) => x.x0 > (etiquette?.x1 ?? 0) && codesDans(x.t).length);
			// la colonne des intitulés s'arrête juste avant le premier code
			const limite = Math.min(...blocsCodes.map((x) => x.x0)) - 8;
			/** @type {{ code: string, x: number }[]} */
			const colonnes = [];
			for (const m of blocsCodes) {
				const cs = codesDans(m.t);
				const larg = (m.x1 - m.x0) / Math.max(cs.length, 1);
				cs.forEach((c, i) => colonnes.push({ code: c, x: m.x0 + larg * (i + 0.5) }));
			}
			if (!colonnes.length) continue;
			const centres = colonnes.map((c) => c.x);
			// une fiche par colonne : un même code peut revenir (produit principal et associé)
			const fiches = colonnes.map((c) => vide(c.code));
			/** @type {string | null} */
			let rubrique = null;
			for (const l of ls.slice(iCode + 1)) {
				const gauche = sansAccent(l.mots.filter((m) => centre(m) <= limite).map((m) => m.t).join(' '));
				if (/nom\s+produit/.test(gauche)) rubrique = 'nom';
				else if (/mention/.test(gauche)) rubrique = 'mention';
				else if (/zone/.test(gauche)) rubrique = 'zone';
				else if (/superficie/.test(gauche)) rubrique = 'surface';
				else if (/recolte\s+totale|re[c ]oite\s+totale/.test(gauche)) rubrique = 'recolte';
				else if (/particuliere/.test(gauche)) rubrique = 'particuliere';
				else if (/volume en/.test(gauche)) rubrique = 'vinification';
				else if (/revendicable/.test(gauche)) rubrique = 'revendicable';
				else if (gauche.trim() && rubrique !== 'revendicable') rubrique = null;
				if (!rubrique) continue;
				for (const m of l.mots.filter((x) => centre(x) > limite)) {
					const p = fiches[plusProche(centres, m)];
					const t = m.t.replace(/[|]/g, '').trim();
					if (!t) continue;
					if (rubrique === 'nom') p.nom = `${p.nom} ${t}`.trim();
					else if (rubrique === 'mention') p.mention = t;
					else if (rubrique === 'zone') p.zone = t.toUpperCase();
					else if (rubrique === 'surface') p.surface ??= lireSurface(t);
					else if (rubrique === 'recolte') p.recolte ??= lireVolume(t);
					else if (rubrique === 'particuliere') p.particuliere ??= lireVolume(t);
					else if (rubrique === 'vinification') p.vinification ??= lireVolume(t);
					else if (rubrique === 'revendicable') p.revendicable ??= lireVolume(t);
				}
			}
			for (const f of fiches) {
				const deja = produits.has(f.code);
				const p = produit(f.code);
				if (!p.nom) p.nom = f.nom;
				p.mention ||= f.mention;
				p.zone ||= f.zone;
				for (const cle of /** @type {const} */ (['surface', 'recolte', 'particuliere', 'vinification', 'revendicable'])) {
					const v = f[cle];
					if (v !== null) p[cle] = deja && p[cle] !== null ? Math.round(((p[cle] ?? 0) + v) * 10000) / 10000 : v;
				}
			}
		} else {
			// ---- Tableau récapitulatif : une ligne par produit
			const entete = ls.slice(Math.max(0, iCode - 2), iCode + 4).flatMap((l) => l.mots);
			const trouve = (/** @type {RegExp} */ r) => entete.find((m) => r.test(sansAccent(m.t)));
			const cols = /** @type {const} */ ([
				['vendus', trouve(/vendu/)],
				['cave', trouve(/apport/)],
				['bailleur', trouve(/vinifi/)],
				['revendicable', trouve(/revendic/)],
				// Déclaration de production (récapitulatif par produit) : volume produit en cave particulière
				['particuliere', trouve(/volume\s+produit/)]
			]).filter(([, m]) => m);
			const centresVol = cols.map(([, m]) => centre(/** @type {Mot} */ (m)));
			// Colonne « Dénomination » : nom du produit, parfois sur deux lignes (le cépage dessous)
			const colNom = trouve(/denomination/);
			const finNom = trouve(/mention/)?.x0 ?? trouve(/superficie/)?.x0 ?? Infinity;
			const dansNom = (/** @type {Mot} */ m) => !!colNom && m.x0 >= colNom.x0 - 20 && m.x1 <= finNom;
			/** @type {ProduitLu | null} */
			let courant = null;
			for (const l of ls.slice(iCode + 1)) {
				const premier = l.mots[0];
				const codes = premier ? codesDans(premier.t) : [];
				if (codes.length !== 1) {
					if (/total/i.test(premier?.t ?? '')) courant = null;
					else if (courant && colNom && l.mots.every(dansNom)) courant.nom = `${courant.nom} ${l.mots.map((m) => m.t).join(' ')}`.trim();
					continue;
				}
				const p = produit(codes[0]);
				courant = p;
				for (const m of l.mots.slice(1)) {
					if (dansNom(m)) {
						p.nom = `${p.nom} ${m.t}`.trim();
						continue;
					}
					const s = lireSurface(m.t);
					if (s !== null) {
						p.surface ??= s;
						continue;
					}
					const v = lireVolume(m.t);
					if (v === null || !centresVol.length) continue;
					const cle = cols[plusProche(centresVol, m)][0];
					p[cle] ??= v;
				}
			}
		}
	}
	return { millesime, cvi, siret, raison, numero, produits: [...produits.values()].sort((a, b) => a.code.localeCompare(b.code)) };
}

/** CSV : une ligne par produit, colonnes reconnues par leur intitulé @param {string} texte */
export function analyserCsv(texte) {
	const sep = (texte.split('\n')[0].match(/;/g)?.length ?? 0) >= (texte.split('\n')[0].match(/,/g)?.length ?? 0) ? ';' : ',';
	const lignesCsv = texte
		.split(/\r?\n/)
		.filter((l) => l.trim())
		.map((l) => l.split(sep).map((c) => c.replace(/^"|"$/g, '').trim()));
	const iEntete = lignesCsv.findIndex((l) => l.some((c) => /code.*produit|produit.*code/i.test(sansAccent(c))));
	if (iEntete < 0) return { millesime: null, cvi: '', siret: '', raison: '', numero: '', produits: [] };
	const entete = lignesCsv[iEntete].map(sansAccent);
	const col = (/** @type {RegExp} */ r) => entete.findIndex((c) => r.test(c));
	const idx = {
		code: col(/code.*produit|produit.*code/),
		nom: col(/(nom|libelle).*produit|^produit$|libelle/),
		mention: col(/mention/),
		zone: col(/zone/),
		surface: col(/surface|superficie/),
		recolte: col(/recolte totale|volume total/),
		vendus: col(/vendu/),
		cave: col(/apport|cooperative/),
		bailleur: col(/bailleur/),
		particuliere: col(/particuliere/),
		vinification: col(/vinification/),
		revendicable: col(/revendic/),
		millesime: col(/millesime|campagne|annee/)
	};
	const num = (/** @type {string | undefined} */ s) => {
		if (!s) return null;
		const surf = lireSurface(s);
		if (surf !== null) return surf;
		const v = Number(s.replace(/\s/g, '').replace(',', '.'));
		return Number.isFinite(v) && s.trim() !== '' ? v : lireVolume(s);
	};
	/** @type {Map<string, ProduitLu>} */
	const produits = new Map();
	let millesime = /** @type {number | null} */ (null);
	for (const l of lignesCsv.slice(iEntete + 1)) {
		const code = idx.code >= 0 ? normaliserCode(l[idx.code] ?? '') : '';
		if (!code || !CODE.test(code.split(' ')[0])) continue;
		millesime ??= idx.millesime >= 0 ? Number(String(l[idx.millesime]).match(/20\d\d/)?.[0]) || null : null;
		produits.set(code, {
			code,
			nom: idx.nom >= 0 ? (l[idx.nom] ?? '') : '',
			mention: idx.mention >= 0 ? (l[idx.mention] ?? '') : '',
			zone: idx.zone >= 0 ? (l[idx.zone] ?? '') : '',
			surface: idx.surface >= 0 ? num(l[idx.surface]) : null,
			recolte: idx.recolte >= 0 ? num(l[idx.recolte]) : null,
			vendus: idx.vendus >= 0 ? num(l[idx.vendus]) : null,
			cave: idx.cave >= 0 ? num(l[idx.cave]) : null,
			bailleur: idx.bailleur >= 0 ? num(l[idx.bailleur]) : null,
			particuliere: idx.particuliere >= 0 ? num(l[idx.particuliere]) : null,
			vinification: idx.vinification >= 0 ? num(l[idx.vinification]) : null,
			revendicable: idx.revendicable >= 0 ? num(l[idx.revendicable]) : null
		});
	}
	return { millesime, cvi: '', siret: '', raison: '', numero: '', produits: [...produits.values()] };
}

/** Ouvre un PDF avec pdf.js (lecture du texte, aperçu) @param {ArrayBuffer} octets */
export async function ouvrirPdf(octets) {
	const pdfjs = await import('pdfjs-dist');
	const worker = await import('pdfjs-dist/build/pdf.worker.min.mjs?url');
	pdfjs.GlobalWorkerOptions.workerSrc = worker.default;
	return pdfjs.getDocument({ data: new Uint8Array(octets.slice(0)) }).promise;
}

/** Morceaux de texte placés comme sur la page affichée (pages en paysage comprises)
 * @param {any[]} items @param {any} vue @param {any} Util @returns {Mot[]} */
export function positionner(items, vue, Util) {
	return items
		.filter((it) => it.str?.trim())
		.map((it) => {
			const t = Util.transform(vue.transform, it.transform);
			const h = Math.hypot(t[2], t[3]) || it.height || 8;
			return { t: it.str, x0: t[4], x1: t[4] + it.width, y0: t[5] - h, y1: t[5] };
		});
}

/** Morceaux de texte d'un PDF (texte réel du document douane) @param {File} fichier */
export async function motsPdf(fichier) {
	const pdfjs = await import('pdfjs-dist');
	const doc = await ouvrirPdf(await fichier.arrayBuffer());
	/** @type {Mot[][]} */
	const pages = [];
	for (let i = 1; i <= doc.numPages; i++) {
		const page = await doc.getPage(i);
		const vue = page.getViewport({ scale: 1 });
		const contenu = await page.getTextContent();
		pages.push(positionner(contenu.items, vue, pdfjs.Util));
	}
	return pages;
}

/** Morceaux de texte d'une image (lecture optique, plus approximative) @param {File[]} fichiers @param {(p: number) => void} [progres] */
export async function motsImages(fichiers, progres = () => {}) {
	const { createWorker } = await import('tesseract.js');
	const w = await createWorker('fra', 1, { logger: (/** @type {any} */ m) => m.status === 'recognizing text' && progres(m.progress) });
	/** @type {Mot[][]} */
	const pages = [];
	try {
		for (const f of fichiers) {
			const r = await w.recognize(f, {}, { blocks: true });
			/** @type {Mot[]} */
			const mots = [];
			for (const b of r.data.blocks ?? [])
				for (const p of b.paragraphs) for (const l of p.lines) for (const m of l.words) if (m.confidence > 15) mots.push({ t: m.text, x0: m.bbox.x0, x1: m.bbox.x1, y0: m.bbox.y0, y1: m.bbox.y1 });
			pages.push(mots);
		}
	} finally {
		await w.terminate();
	}
	return pages;
}
