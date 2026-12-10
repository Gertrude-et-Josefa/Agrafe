/**
 * Mise en forme simple et sûre d'un texte Markdown (documents, résumés, imports Notion).
 * Tout le HTML saisi est neutralisé ; seules les marques Markdown courantes sont rendues.
 * Les cases « - [ ] » reçoivent un numéro (data-case) pour pouvoir être cochées.
 */

/** @param {string} s */
const echapper = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

/** @param {string} s texte déjà échappé */
function enLigne(s) {
	return s
		.replace(/`([^`]+)`/g, '<code>$1</code>')
		.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
		.replace(/(^|[^*])\*([^*\s][^*]*)\*/g, '$1<em>$2</em>')
		.replace(/\[([^\]]+)\]\((https?:\/\/[^)\s]+)\)/g, '<a href="$2" target="_blank" rel="noopener noreferrer">$1</a>');
}

/** @param {string} texte @returns {string} */
export function versHTML(texte) {
	const lignes = String(texte ?? '').replace(/\r\n?/g, '\n').split('\n');
	/** @type {string[]} */
	const sortie = [];
	let i = 0;
	let numeroCase = 0;
	/** @type {string[]} */
	let paragraphe = [];
	const fermerParagraphe = () => {
		if (paragraphe.length) sortie.push(`<p>${paragraphe.map((l) => enLigne(echapper(l))).join('<br>')}</p>`);
		paragraphe = [];
	};

	while (i < lignes.length) {
		const l = lignes[i];
		const t = l.trim();
		if (!t) {
			fermerParagraphe();
			i++;
			continue;
		}
		const titre = t.match(/^(#{1,4})\s+(.*)$/);
		if (titre) {
			fermerParagraphe();
			const n = Math.min(titre[1].length + 1, 5);
			sortie.push(`<h${n}>${enLigne(echapper(titre[2]))}</h${n}>`);
			i++;
			continue;
		}
		if (/^(-{3,}|\*{3,})$/.test(t)) {
			fermerParagraphe();
			sortie.push('<hr>');
			i++;
			continue;
		}
		// Tableau : lignes « | a | b | »
		if (t.startsWith('|') && t.endsWith('|')) {
			fermerParagraphe();
			/** @type {string[][]} */
			const rangs = [];
			while (i < lignes.length && lignes[i].trim().startsWith('|')) {
				const cellules = lignes[i].trim().slice(1, -1).split('|').map((c) => c.trim());
				if (!cellules.every((c) => /^:?-{2,}:?$/.test(c))) rangs.push(cellules);
				i++;
			}
			const [tete, ...corps] = rangs;
			sortie.push(
				`<div class="md-tableau"><table><thead><tr>${(tete ?? []).map((c) => `<th>${enLigne(echapper(c))}</th>`).join('')}</tr></thead><tbody>${corps
					.map((r) => `<tr>${r.map((c) => `<td>${enLigne(echapper(c))}</td>`).join('')}</tr>`)
					.join('')}</tbody></table></div>`
			);
			continue;
		}
		// Listes (puces, numéros, cases)
		if (/^([-*+]|\d+[.)])\s+/.test(t)) {
			fermerParagraphe();
			const numerotee = /^\d+[.)]/.test(t);
			/** @type {string[]} */
			const items = [];
			let avecCases = false;
			while (i < lignes.length && /^\s*([-*+]|\d+[.)])\s+/.test(lignes[i])) {
				const contenu = lignes[i].trim().replace(/^([-*+]|\d+[.)])\s+/, '');
				const cas = contenu.match(/^\[([ xX])\]\s*(.*)$/);
				if (cas) {
					avecCases = true;
					const coche = cas[1] !== ' ';
					items.push(
						`<li class="md-case"><input type="checkbox" data-case="${numeroCase++}"${coche ? ' checked' : ''} aria-label="${echapper(cas[2])}"><span${coche ? ' class="md-fait"' : ''}>${enLigne(echapper(cas[2]))}</span></li>`
					);
				} else items.push(`<li>${enLigne(echapper(contenu))}</li>`);
				i++;
			}
			const balise = numerotee ? 'ol' : 'ul';
			sortie.push(`<${balise}${avecCases ? ' class="md-cases"' : ''}>${items.join('')}</${balise}>`);
			continue;
		}
		if (t.startsWith('>')) {
			fermerParagraphe();
			sortie.push(`<blockquote>${enLigne(echapper(t.replace(/^>\s?/, '')))}</blockquote>`);
			i++;
			continue;
		}
		paragraphe.push(t);
		i++;
	}
	fermerParagraphe();
	return sortie.join('\n');
}

/**
 * Coche ou décoche la n-ième case « - [ ] » du texte.
 * @param {string} texte @param {number} n @param {boolean} coche
 */
export function basculerCase(texte, n, coche) {
	let compteur = -1;
	return texte.replace(/^(\s*(?:[-*+]|\d+[.)])\s+)\[([ xX])\]/gm, (m, debut) => {
		compteur++;
		return compteur === n ? `${debut}[${coche ? 'x' : ' '}]` : m;
	});
}

/** Tableau CSV → tableau Markdown @param {string[][]} lignes */
export function csvVersMarkdown(lignes) {
	if (!lignes.length) return '';
	const nettoyer = (/** @type {string} */ c) => c.replace(/\|/g, '/').replace(/\n/g, ' ').trim();
	const [tete, ...corps] = lignes;
	return [
		`| ${tete.map(nettoyer).join(' | ')} |`,
		`| ${tete.map(() => '---').join(' | ')} |`,
		...corps.map((r) => `| ${tete.map((_, i) => nettoyer(r[i] ?? '')).join(' | ')} |`)
	].join('\n');
}
