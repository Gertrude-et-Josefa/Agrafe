<script>
	import { lireDuree, ecrireDuree } from '#lib/duree.js';

	/**
	 * Durée entre début et fin. Saisir une durée appelle onduree(minutes) :
	 * le formulaire décale la fin ou le début selon le dernier champ utilisé.
	 * @type {{ id: string, debut: Date | null, fin: Date | null, onduree: (minutes: number) => void }}
	 */
	let { id, debut, fin, onduree } = $props();

	let enSaisie = $state(false);
	let texte = $state('');

	let calculee = $derived(
		debut && fin && !isNaN(debut.getTime()) && !isNaN(fin.getTime()) && fin > debut
			? ecrireDuree((fin.getTime() - debut.getTime()) / 60_000)
			: ''
	);

	function saisir() {
		const m = lireDuree(texte);
		if (m && m > 0) onduree(m);
	}
</script>

<input
	{id}
	inputmode="numeric"
	value={enSaisie ? texte : calculee}
	onfocus={(e) => ((enSaisie = true), (texte = calculee), e.currentTarget.select())}
	oninput={(e) => ((texte = e.currentTarget.value), saisir())}
	onblur={() => (enSaisie = false)}
/>
