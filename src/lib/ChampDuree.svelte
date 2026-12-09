<script>
	/**
	 * Durée entre début et fin, au format h:mm:ss (les deux-points restent en place).
	 * Les chiffres se remplissent par la droite : 1, 5, 0, 0 → 0:15:00.
	 * Saisir une durée appelle onduree(secondes) : le formulaire décale la fin ou le début.
	 * @type {{ id: string, debut: Date | null, fin: Date | null, onduree: (secondes: number) => void }}
	 */
	let { id, debut, fin, onduree } = $props();

	let enSaisie = $state(false);
	let chiffres = $state('');

	/** 3725 → « 1:02:05 » @param {number} sec */
	function ecrire(sec) {
		const s = Math.max(0, Math.round(sec));
		const p = (/** @type {number} */ n) => String(n).padStart(2, '0');
		return `${Math.floor(s / 3600)}:${p(Math.floor((s % 3600) / 60))}:${p(s % 60)}`;
	}

	let calculee = $derived(
		debut && fin && !isNaN(debut.getTime()) && !isNaN(fin.getTime()) && fin > debut
			? ecrire((fin.getTime() - debut.getTime()) / 1000)
			: '0:00:00'
	);

	/** « 13000 » → « 1:30:00 » @param {string} c */
	function formater(c) {
		const p = c.replace(/^0+/, '').padStart(5, '0');
		return `${Number(p.slice(0, -4))}:${p.slice(-4, -2)}:${p.slice(-2)}`;
	}

	/** @param {Event & { currentTarget: HTMLInputElement }} e */
	function saisir(e) {
		chiffres = e.currentTarget.value.replace(/\D/g, '').replace(/^0+/, '').slice(0, 7);
		const texte = formater(chiffres);
		e.currentTarget.value = texte;
		e.currentTarget.setSelectionRange(texte.length, texte.length);
		const [h, m, s] = texte.split(':').map(Number);
		const secondes = h * 3600 + m * 60 + s;
		if (secondes > 0) onduree(secondes);
	}
</script>

<input
	{id}
	inputmode="numeric"
	value={enSaisie ? formater(chiffres) : calculee}
	onfocus={(e) => {
		enSaisie = true;
		chiffres = calculee.replace(/\D/g, '').replace(/^0+/, '');
		e.currentTarget.select();
	}}
	oninput={saisir}
	onblur={() => (enSaisie = false)}
/>
