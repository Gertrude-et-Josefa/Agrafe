<script>
	import { tick } from 'svelte';
	import { ref, projetsDuClient, creerEtiquette, clientsActifs, etiquettesActives, entreprisesDuClient } from '#lib/referentiel.svelte.js';

	/**
	 * Champ de note avec raccourcis :
	 *   @client     choisit le client
	 *   #projet     choisit (ou crée) un projet du client
	 *   +étiquette  coche une étiquette
	 * Le raccourci choisi est retiré du texte de la note.
	 * @type {{
	 *   value: string,
	 *   champ?: HTMLInputElement,
	 *   id?: string,
	 *   placeholder?: string,
	 *   clientId: string | null,
	 *   etiquettes?: string[],
	 *   onclient: (id: string, entrepriseId?: string | null) => void | Promise<void>,
	 *   onprojet: (id: string) => void | Promise<void>,
	 *   onnouveauprojet: (nom: string) => void | Promise<void>,
 *   onnouveauclient?: (nom: string) => void | Promise<void>,
	 *   onetiquette?: (id: string) => void | Promise<void>,
	 *   onmodifie?: () => void
	 * }}
	 */
	let {
		value = $bindable(''),
		champ = $bindable(),
		id = undefined,
		placeholder = '@client #projet +étiquette',
		clientId,
		etiquettes = [],
		onclient,
		onprojet,
		onnouveauprojet,
		onnouveauclient = undefined,
		onetiquette = undefined,
		onmodifie = undefined
	} = $props();

	/** @type {{ signe: string, requete: string, debut: number, fin: number } | null} */
	let jeton = $state(null);
	let choix = $state(0);

	const sansAccent = (s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

	/** Repère un raccourci en cours de frappe juste avant le curseur */
	function reperer() {
		const fin = champ?.selectionStart ?? value.length;
		const avant = value.slice(0, fin);
		const m = avant.match(/(^|\s)([@#+])([^@#+]*)$/);
		if (!m || (m[2] === '+' && !onetiquette)) {
			jeton = null;
			return;
		}
		jeton = { signe: m[2], requete: m[3], debut: fin - m[3].length - 1, fin };
		choix = 0;
	}

	/** @typedef {{ type: string, libelle: string, id?: string, nom?: string, entreprise?: string | null }} Proposition */
	/** @type {Proposition[]} */
	let propositions = $derived.by(() => {
		if (!jeton) return [];
		const q = sansAccent(jeton.requete.trim());
		const garde = (nom) => !q || sansAccent(nom).includes(q);
		if (jeton.signe === '@') {
			/** @type {Proposition[]} */
			// Un client est trouvé par son nom ou par le nom de l'une de ses entreprises (affichées entre parenthèses)
			const liste = [];
			for (const c of clientsActifs()) {
				const entreprises = q ? entreprisesDuClient(c.id).filter((e) => garde(e.nom)) : [];
				if (!garde(c.nom) && !entreprises.length) continue;
				const parenthese = entreprises.length ? ` (${entreprises.map((e) => e.nom).join(', ')})` : '';
				liste.push({ type: 'client', id: c.id, libelle: '@' + c.nom + parenthese, entreprise: entreprises.length === 1 ? entreprises[0].id : null });
				if (liste.length === 8) break;
			}
			const nom = jeton.requete.trim();
			if (onnouveauclient && nom && !ref.clients.some((c) => sansAccent(c.nom) === q) && !ref.entreprises.some((e) => sansAccent(e.nom) === q)) {
				liste.push({ type: 'nouveauclient', nom, libelle: `Créer le client @${nom}` });
			}
			return liste;
		}
		if (jeton.signe === '#') {
			if (!clientId) return [{ type: 'info', libelle: "Choisissez d'abord un client avec @" }];
			/** @type {Proposition[]} */
			const liste = projetsDuClient(clientId)
				.filter((p) => garde(p.nom))
				.slice(0, 8)
				.map((p) => ({ type: 'projet', id: p.id, libelle: '#' + p.nom }));
			const nom = jeton.requete.trim();
			if (nom && !projetsDuClient(clientId).some((p) => sansAccent(p.nom) === q)) {
				liste.push({ type: 'nouveau', nom, libelle: `Créer le projet #${nom}` });
			}
			return liste;
		}
		/** @type {Proposition[]} */
		const liste = etiquettesActives()
			.filter((e) => garde(e.nom))
			.slice(0, 8)
			.map((e) => ({ type: 'etiquette', id: e.id, libelle: (etiquettes.includes(e.id) ? '✓ +' : '+') + e.nom }));
		const nom = jeton.requete.trim();
		if (nom && !ref.etiquettes.some((e) => sansAccent(e.nom) === q)) {
			liste.push({ type: 'nouvelleetiquette', nom, libelle: `Créer l'étiquette +${nom}` });
		}
		return liste;
	});

	// Sans correspondance et après un espace, on considère que ce n'était pas un raccourci
	// Après un espace sans aucune correspondance, ce n'était pas un raccourci : on referme
	// (un nom en plusieurs mots se crée alors avec « + Nouveau… » dans la liste).
	let ouvert = $derived.by(() => {
		const requete = /** @type {any} */ (jeton)?.requete ?? '';
		if (!jeton || propositions.length === 0) return false;
		const queCreation = propositions.every((p) => ['nouveau', 'nouveauclient', 'nouvelleetiquette'].includes(p.type));
		return !(/\s/.test(requete.trim()) && queCreation);
	});

	/** @param {any} p */
	async function valider(p) {
		if (!jeton || p.type === 'info') return;
		const { debut, fin } = jeton;
		const reste = (value.slice(0, debut) + value.slice(fin)).replace(/\s{2,}/g, ' ');
		const curseur = Math.min(debut, reste.length);
		value = reste.trimStart();
		jeton = null;
		if (p.type === 'client') await onclient(p.id, p.entreprise ?? null);
		else if (p.type === 'projet') await onprojet(p.id);
		else if (p.type === 'nouveau') await onnouveauprojet(p.nom);
		else if (p.type === 'nouveauclient') await onnouveauclient?.(p.nom);
		else if (p.type === 'etiquette') await onetiquette?.(p.id);
		else if (p.type === 'nouvelleetiquette') await onetiquette?.((await creerEtiquette(p.nom)).id);
		onmodifie?.();
		await tick();
		champ?.focus();
		const pos = Math.max(0, curseur - (reste.length - value.length));
		champ?.setSelectionRange(pos, pos);
	}

	/** @param {KeyboardEvent} e */
	function touche(e) {
		if (!ouvert) return;
		if (e.key === 'ArrowDown') {
			e.preventDefault();
			choix = (choix + 1) % propositions.length;
		} else if (e.key === 'ArrowUp') {
			e.preventDefault();
			choix = (choix - 1 + propositions.length) % propositions.length;
		} else if (e.key === 'Enter' || e.key === 'Tab') {
			e.preventDefault();
			valider(propositions[choix]);
		} else if (e.key === 'Escape') {
			e.preventDefault();
			jeton = null;
		}
	}
</script>

<div class="note-rapide">
	<input
		{id}
		bind:this={champ}
		bind:value
		{placeholder}
		autocomplete="off"
		role="combobox"
		aria-expanded={ouvert}
		aria-controls="propositions-note"
		aria-autocomplete="list"
		oninput={() => (reperer(), onmodifie?.())}
		onkeydown={touche}
		onclick={reperer}
		onblur={() => setTimeout(() => (jeton = null), 150)}
	/>
	{#if ouvert}
		<ul id="propositions-note" role="listbox">
			{#each propositions as p, i (p.type + (p.id ?? p.nom ?? "") + i)}
				<li
					role="option"
					aria-selected={i === choix}
					class:info={p.type === 'info'}
					onmousedown={(e) => (e.preventDefault(), valider(p))}
				>
					{p.libelle}
				</li>
			{/each}
		</ul>
	{/if}
</div>

<style>
	.note-rapide {
		position: relative;
	}
	ul {
		position: absolute;
		left: 0;
		right: 0;
		top: 100%;
		margin: 0.2rem 0 0;
		padding: 0.25rem;
		list-style: none;
		background: #fff;
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: 0 4px 14px rgb(0 0 0 / 0.12);
		z-index: 10;
		max-height: 260px;
		overflow: auto;
	}
	li {
		padding: 0.45rem 0.6rem;
		border-radius: calc(var(--rayon) / 2);
		cursor: pointer;
	}
	li[aria-selected='true'] {
		background: var(--accent-clair);
	}
	li.info {
		color: var(--texte-doux);
		cursor: default;
	}
</style>
