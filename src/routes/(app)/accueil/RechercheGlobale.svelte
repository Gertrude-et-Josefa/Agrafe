<script>
	import { goto } from '$app/navigation';
	import { ref, nomClient } from '#lib/referentiel.svelte.js';
	import { fiches, nomOrganisme } from '#lib/fiches.svelte.js';
	import { taches, libelleTache, estFaite } from '#lib/taches.svelte.js';

	let texte = $state('');
	let surligne = $state(0);
	const sansAccent = (/** @type {string} */ s) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

	const resultats = $derived.by(() => {
		const q = sansAccent(texte.trim());
		if (q.length < 2) return [];
		const garde = (/** @type {string} */ s) => sansAccent(s ?? '').includes(q);
		/** @type {{ cle: string, libelle: string, sous: string, href: string }[]} */
		const r = [];
		for (const c of ref.clients.filter((c) => !c.archived_at && garde(c.nom))) r.push({ cle: 'c' + c.id, libelle: c.nom, sous: 'Client', href: `/clients/${c.id}` });
		for (const e of ref.entreprises.filter((e) => !e.archived_at && garde(e.nom)))
			r.push({ cle: 'e' + e.id, libelle: e.nom, sous: `Entreprise · ${nomClient(e.client_id)}`, href: `/clients/${e.client_id}?onglet=${e.id}` });
		for (const c of fiches.contacts.filter((c) => !c.archived_at && garde(`${c.prenom ?? ''} ${c.nom ?? ''}`)))
			r.push({ cle: 'p' + c.id, libelle: `${c.prenom ?? ''} ${c.nom ?? ''}`.trim(), sous: ['Contact', c.fonction, nomOrganisme(c.organisme_id)].filter(Boolean).join(' · '), href: `/partenaires?contact=${c.id}` });
		for (const t of taches.liste.filter((t) => !estFaite(t) && garde(libelleTache(t))).slice(0, 5)) {
			const ent = ref.entreprises.find((e) => e.id === t.entreprise_id);
			r.push({ cle: 't' + t.id, libelle: libelleTache(t), sous: `Tâche · ${ent?.nom ?? ''}`, href: ent ? `/clients/${ent.client_id}?onglet=${ent.id}&sous=taches` : '/taches' });
		}
		return r.slice(0, 10);
	});

	/** @param {string} href */
	function aller(href) {
		texte = '';
		goto(href);
	}

	/** @param {KeyboardEvent} e */
	function touche(e) {
		if (!resultats.length) return;
		if (e.key === 'ArrowDown') {
			e.preventDefault();
			surligne = (surligne + 1) % resultats.length;
		} else if (e.key === 'ArrowUp') {
			e.preventDefault();
			surligne = (surligne - 1 + resultats.length) % resultats.length;
		} else if (e.key === 'Enter') {
			e.preventDefault();
			aller(resultats[surligne].href);
		} else if (e.key === 'Escape') texte = '';
	}
</script>

<div class="recherche">
	<label for="recherche-globale" class="visuellement-cache">Rechercher</label>
	<input
		id="recherche-globale"
		type="search"
		placeholder="Rechercher"
		autocomplete="off"
		bind:value={texte}
		oninput={() => (surligne = 0)}
		onkeydown={touche}
		role="combobox"
		aria-expanded={resultats.length > 0}
		aria-controls="resultats-globaux"
	/>
	{#if resultats.length}
		<ul id="resultats-globaux" role="listbox" aria-label="Résultats">
			{#each resultats as r, i (r.cle)}
				<li role="option" aria-selected={i === surligne}>
					<button type="button" onmousedown={(e) => e.preventDefault()} onclick={() => aller(r.href)}>
						<strong>{r.libelle}</strong><small>{r.sous}</small>
					</button>
				</li>
			{/each}
		</ul>
	{/if}
</div>

<style>
	.recherche {
		position: relative;
		flex: 0 1 320px;
		min-width: 0;
	}
	input {
		width: 100%;
		border-radius: 999px;
	}
	ul {
		position: absolute;
		right: 0;
		top: calc(100% + 0.3rem);
		z-index: 25;
		list-style: none;
		margin: 0;
		padding: 0.35rem;
		width: min(360px, 90vw);
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: var(--ombre);
	}
	button {
		width: 100%;
		display: flex;
		flex-direction: column;
		text-align: left;
		font: inherit;
		padding: 0.5rem 0.6rem;
		border: 0;
		border-radius: var(--rayon-champ);
		background: transparent;
		color: var(--petrole);
		cursor: pointer;
	}
	[aria-selected='true'] button {
		background: var(--accent-clair);
	}
	small {
		color: var(--texte-doux);
	}
</style>
