/** Outils de calcul et d'affichage des durées. */

/** Durée en secondes entre deux dates (fin absente = maintenant). */
export function secondes(debut, fin) {
	const a = new Date(debut).getTime();
	const b = fin ? new Date(fin).getTime() : Date.now();
	return Math.max(0, Math.round((b - a) / 1000));
}

/** Arrondi par tranches entamées (ex. 15 min : 16 min -> 30 min). */
export function minutesArrondies(sec, pas = 15) {
	const min = sec / 60;
	if (min <= 0) return 0;
	return Math.ceil(min / pas) * pas;
}

/** 62 min -> « 1:02 » (heures:minutes) */
export function hm(minutes) {
	const m = Math.round(minutes);
	const h = Math.floor(m / 60);
	const r = m % 60;
	return `${h}:${String(r).padStart(2, '0')}`;
}

/** 3725 s -> « 01:02:05 » (chrono) */
export function hms(sec) {
	const h = Math.floor(sec / 3600);
	const m = Math.floor((sec % 3600) / 60);
	const s = sec % 60;
	return [h, m, s].map((n) => String(n).padStart(2, '0')).join(':');
}

/** Heures décimales pour l'export (1 h 30 -> 1,5). */
export function decimales(minutes) {
	return (Math.round((minutes / 60) * 100) / 100).toLocaleString('fr-FR');
}

/** Date au format jj/mm/aaaa */
export function jour(date) {
	return new Date(date).toLocaleDateString('fr-FR');
}

/** Heure au format hh:mm */
export function heure(date) {
	return new Date(date).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
}

/** Valeur pour un champ <input type="datetime-local"> (heure locale) */
export function versChampDate(date) {
	const d = new Date(date);
	const p = (n) => String(n).padStart(2, '0');
	return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;
}

/** Valeur d'un champ <input type="date"> (aaaa-mm-jj) en heure locale */
export function versChampJour(date) {
	return versChampDate(date).slice(0, 10);
}

/** Nombre de jours ouvrés (lundi à vendredi) entre deux dates incluses. */
export function joursOuvres(du, au) {
	let n = 0;
	const d = new Date(du);
	d.setHours(0, 0, 0, 0);
	const fin = new Date(au);
	fin.setHours(0, 0, 0, 0);
	while (d <= fin) {
		const j = d.getDay();
		if (j !== 0 && j !== 6) n++;
		d.setDate(d.getDate() + 1);
	}
	return n;
}

/**
 * Lit une durée saisie librement : « 15 », « 1:30 », « 1h30 », « 1 h », « 45 min ».
 * Un nombre seul est compris en minutes. @param {string} texte @returns {number | null}
 */
export function lireDuree(texte) {
	const t = texte.trim().toLowerCase().replace(/\s+/g, '').replace(/min$/, '');
	let m = t.match(/^(\d+)$/);
	if (m) return Number(m[1]);
	m = t.match(/^(\d+)[:h](\d{0,2})$/);
	if (m) return Number(m[1]) * 60 + Number(m[2] || 0);
	return null;
}

/** Durée en minutes vers « 1:05 ». @param {number} minutes */
export function ecrireDuree(minutes) {
	const m = Math.max(0, Math.round(minutes));
	return `${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}`;
}

/** Secondes vers « 03:35 » (heures:minutes, temps réel, secondes ignorées) @param {number} sec */
export function hhmm(sec) {
	const m = Math.floor(Math.max(0, sec) / 60);
	return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
}
