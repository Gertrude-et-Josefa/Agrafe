/**
 * Images d'un collage (capture d'écran, image copiée, fichier image copié dans le Finder).
 * Les navigateurs ne les exposent pas tous au même endroit : on regarde les fichiers puis les éléments.
 * @param {ClipboardEvent} e
 * @returns {File[]}
 */
export function imagesCollees(e) {
	const d = e.clipboardData;
	if (!d) return [];
	/** @type {File[]} */
	let images = [...(d.files ?? [])].filter((f) => f.type.startsWith('image/'));
	if (!images.length)
		images = [...(d.items ?? [])]
			.filter((i) => i.kind === 'file' && i.type.startsWith('image/'))
			.map((i) => i.getAsFile())
			.filter((f) => f !== null);
	const h = new Date().toLocaleTimeString('fr-FR').replace(/:/g, '-');
	return images.map((f, i) => {
		const ext = (f.type.split('/')[1] || 'png').replace('jpeg', 'jpg');
		const nom = f.name && f.name !== 'image.png' && !/^image\.\w+$/.test(f.name) ? f.name : `Image collée ${h}${images.length > 1 ? `-${i + 1}` : ''}.${ext}`;
		return new File([f], nom, { type: f.type });
	});
}
