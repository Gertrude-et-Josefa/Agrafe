<script>
	import { ecrireDuree } from '#lib/duree.js';

	/**
	 * Durée entre début et fin, au format h:mm (les deux-points restent en place).
	 * Les chiffres se remplissent par la droite : 1, 5 → 0:15 ; 1, 3, 0 → 1:30.
	 * Saisir une durée appelle onduree(minutes) : le formulaire décale la fin ou le début.
	 * @type {{ id: string, debut: Date | null, fin: Date | null, onduree: (minutes: number) => void }}
	 */
	let { id, debut, fin, onduree } = $props();

	let enSaisie = $state(false);
	let chiffres = $state('');

	let calculee = $derived(
		debut && fin && !isNaN(debut.getTime()) && !isNaN(fin.getTime()) && fin > debut
			? ecrireDuree((fin.getTime() - debut.getTime()) / 60_000)
			: '0:00'
	);

	/** « 130 » → « 1:30 » @param {string} c */
	function formater(c) {
		const p = c.replace(/^0+/, '').padStart(3, '0');
		return `${Number(p.slice(0, -2))}:${p.slice(-2)}`;
	}

	/** @param {Event & { currentTarget: HTMLInputElement }} e */
	function saisir(e) {
		chiffres = e.currentTarget.value.replace(/\D/g, '').replace(/^0+/, '').slice(0, 5);
		const texte = formater(chiffres);
		e.currentTarget.value = texte;
		e.currentTarget.setSelectionRange(texte.length, texte.length);
		const [h, m] = texte.split(':').map(Number);
		const minutes = h * 60 + m;
		if (minutes > 0) onduree(minutes);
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
