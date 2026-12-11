<script>
	import { tick } from 'svelte';
	import { confirmer } from '#lib/confirmation.svelte.js';
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { espaceActif } from '#lib/espace.svelte.js';
	import { ouvrirPdf } from '#lib/declarationRecolte.js';
	import { DECLARATIONS, INFOS, info, zonesDuFormulaire, proposerCorrespondance } from '#lib/trames.js';

	let erreur = $state('');
	let disponible = $state(true);
	let envoi = $state(false);
	/** @type {any[]} */
	let trames = $state([]);
	/** @type {any | null} trame ouverte */
	let edition = $state(null);
	/** @type {Awaited<ReturnType<typeof zonesDuFormulaire>>} */
	let zones = $state([]);
	/** @type {string | null} */
	let zoneChoisie = $state(null);
	/** @type {HTMLCanvasElement[]} */
	let toiles = $state([]);
	let nbPages = $state(0);
	/** @type {ArrayBuffer | null} */
	let octets = null;

	const groupes = [...new Set(INFOS.map((i) => i.groupe))];

	$effect(() => {
		const esp = espaceActif()?.id;
		if (!esp) return;
		supabase
			.from('trames')
			.select('*')
			.eq('espace_id', esp)
			.is('deleted_at', null)
			.order('nom')
			.then(({ data, error }) => {
				if (error) disponible = false;
				else trames = data ?? [];
			});
	});

	/** @param {() => Promise<any>} action */
	async function agir(action) {
		erreur = '';
		envoi = true;
		try {
			await action();
		} catch (e) {
			erreur = messageErreur(e);
		} finally {
			envoi = false;
		}
	}

	/** Textes imprimés du PDF, avec leur position @param {any} doc */
	async function textesDu(doc) {
		/** @type {{ t: string, x0: number, x1: number, y0: number, y1: number, page: number }[]} */
		const res = [];
		for (let i = 1; i <= doc.numPages; i++) {
			const p = await doc.getPage(i);
			const v = p.getViewport({ scale: 1 });
			const ct = await p.getTextContent();
			for (const it of /** @type {any[]} */ (ct.items))
				if (it.str?.trim()) {
					const h = Math.abs(it.transform[3]) || 8;
					const y = v.height - it.transform[5];
					res.push({ t: it.str, x0: it.transform[4], x1: it.transform[4] + it.width, y0: y - h, y1: y, page: i - 1 });
				}
		}
		return res;
	}

	/** Dépose un formulaire : zones lues, correspondance proposée d'après les intitulés @param {Event} e */
	function deposer(e) {
		const input = /** @type {HTMLInputElement} */ (e.currentTarget);
		const fichier = input.files?.[0];
		input.value = '';
		if (!fichier) return;
		agir(async () => {
			const o = await fichier.arrayBuffer();
			const z = await zonesDuFormulaire(o);
			if (!z.length) throw new Error("Ce PDF n'a pas de zones à remplir. Il faut un formulaire PDF (avec des champs).");
			const champs = proposerCorrespondance(z, await textesDu(await ouvrirPdf(o)));
			const esp = espaceActif()?.id;
			const id = crypto.randomUUID();
			const chemin = `${esp}/${id}/${fichier.name.replace(/[^\w.\-]+/g, '_')}`;
			const { error: e1 } = await supabase.storage.from('fichiers').upload(chemin, fichier, { contentType: 'application/pdf' });
			if (e1) throw e1;
			const { data: f, error: e2 } = await supabase.from('fichiers').insert({ espace_id: esp, chemin, nom: fichier.name, taille: fichier.size, type: 'application/pdf' }).select().single();
			if (e2) throw e2;
			const nom = fichier.name.replace(/\.pdf$/i, '').replace(/[_-]+/g, ' ').trim();
			const declaration = /condition/i.test(nom) ? 'conditionnement' : /revendic/i.test(nom) ? 'revendication' : /vrac|transaction/i.test(nom) ? 'transaction_vrac' : /repli/i.test(nom) ? 'repli' : /d[ée]class/i.test(nom) ? 'declassement' : /renonc/i.test(nom) ? 'renonciation' : /changement/i.test(nom) ? 'changement_denomination' : null;
			const { data: t, error: e3 } = await supabase.from('trames').insert({ espace_id: esp, nom, declaration, fichier_id: f.id, champs }).select().single();
			if (e3) throw e3;
			trames = [...trames, t].sort((a, b) => a.nom.localeCompare(b.nom, 'fr'));
			await ouvrir(t, o);
		});
	}

	/** @param {any} t @param {ArrayBuffer} [deja] */
	async function ouvrir(t, deja) {
		erreur = '';
		edition = { ...t, champs: (t.champs ?? []).map((/** @type {any} */ c) => ({ ...c })) };
		zoneChoisie = null;
		zones = [];
		try {
			if (deja) octets = deja;
			else {
				const { data: f } = await supabase.from('fichiers').select('chemin').eq('id', t.fichier_id).single();
				const { data, error } = await supabase.storage.from('fichiers').download(f?.chemin ?? '');
				if (error) throw error;
				octets = await data.arrayBuffer();
			}
			zones = await zonesDuFormulaire(octets);
			// zones lues mais absentes de la correspondance enregistrée
			for (const z of zones) if (!edition.champs.some((/** @type {any} */ c) => c.champ === z.nom)) edition.champs.push({ champ: z.nom, info: null, ligne: null });
			const doc = await ouvrirPdf(octets);
			nbPages = doc.numPages;
			await tick();
			for (let i = 1; i <= doc.numPages; i++) {
				const toile = toiles[i - 1];
				if (!toile) continue;
				const page = await doc.getPage(i);
				const v1 = page.getViewport({ scale: 1 });
				const v = page.getViewport({ scale: Math.min(2.5, (toile.parentElement?.clientWidth ?? 800) * 2 / v1.width) });
				toile.width = v.width;
				toile.height = v.height;
				await page.render({ canvasContext: /** @type {CanvasRenderingContext2D} */ (toile.getContext('2d')), viewport: v, canvas: toile }).promise;
			}
		} catch (e) {
			erreur = messageErreur(e);
		}
	}

	/** @param {string} nom */
	const correspondance = (nom) => edition?.champs.find((/** @type {any} */ c) => c.champ === nom);
	/** @param {string} nom */
	function choisir(nom) {
		zoneChoisie = nom;
		document.getElementById(`zone-${nom}`)?.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
		document.getElementById(`info-${nom}`)?.focus({ preventScroll: true });
	}
	/** @param {any} c @param {string} v */
	function changerInfo(c, v) {
		c.info = v || null;
		const i = v ? info(v) : null;
		if (!i?.ligne) c.ligne = null;
		else if (!c.ligne) c.ligne = Math.max(0, ...edition.champs.filter((/** @type {any} */ x) => x !== c && x.info === v).map((/** @type {any} */ x) => x.ligne ?? 0)) + 1;
	}
	const libelleZone = (/** @type {string} */ nom) => nom.replace(/#C3#A0/g, 'à');
	const nbReliees = (/** @type {any} */ t) => (t.champs ?? []).filter((/** @type {any} */ c) => c.info).length;
	const nomDeclaration = (/** @type {string | null} */ d) => DECLARATIONS.find(([k]) => k === d)?.[1] ?? '';

	function enregistrer() {
		const e = edition;
		if (!e?.nom?.trim()) return;
		agir(async () => {
			const valeurs = { nom: e.nom.trim(), declaration: e.declaration || null, champs: e.champs.map((/** @type {any} */ c) => ({ champ: c.champ, info: c.info, ligne: c.ligne ? Number(c.ligne) : null })) };
			const { error } = await supabase.from('trames').update(valeurs).eq('id', e.id);
			if (error) throw error;
			Object.assign(/** @type {any} */ (trames.find((t) => t.id === e.id)), valeurs);
			edition = null;
		});
	}
	async function supprimer() {
		const e = edition;
		if (!e || !(await confirmer(`Supprimer la trame « ${e.nom} » ? Elle part dans la corbeille pendant 30 jours.`))) return;
		agir(async () => {
			const { error } = await supabase.from('trames').update({ deleted_at: new Date().toISOString() }).eq('id', e.id);
			if (error) throw error;
			trames = trames.filter((t) => t.id !== e.id);
			edition = null;
		});
	}
</script>

{#if !disponible}
	<p class="message erreur">Trames : la base n'est pas encore à jour (migration 34 à passer dans Supabase).</p>
{:else}
	{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

	{#if !edition}
		<section class="carte">
			{#if trames.length}
				<ul class="liste">
					{#each trames as t (t.id)}
						<li>
							<button type="button" class="ouvrir" onclick={() => ouvrir(t)}>
								<strong>{t.nom}</strong>
								<span class="doux">{[nomDeclaration(t.declaration), `${nbReliees(t)} zone${nbReliees(t) > 1 ? 's' : ''} reliée${nbReliees(t) > 1 ? 's' : ''}`].filter(Boolean).join(' · ')}</span>
							</button>
						</li>
					{/each}
				</ul>
			{/if}
			<label class="bouton" class:inactif={envoi}>
				{envoi ? 'Lecture…' : '+ Trame (formulaire PDF)'}
				<input type="file" class="visuellement-cache" accept="application/pdf,.pdf" disabled={envoi} onchange={deposer} />
			</label>
		</section>
	{:else}
		<section class="carte">
			<div class="entete">
				<div><label for="tr-nom">Nom</label><input id="tr-nom" bind:value={edition.nom} /></div>
				<div>
					<label for="tr-dec">Déclaration</label>
					<select id="tr-dec" bind:value={edition.declaration}>
						<option value={null}>Aucune</option>
						{#each DECLARATIONS as [k, n] (k)}<option value={k}>{n}</option>{/each}
					</select>
				</div>
			</div>

			<div class="travail">
				<div class="apercu">
					{#each Array(nbPages) as _, i (i)}
						<div class="page">
							<canvas bind:this={toiles[i]}></canvas>
							{#each zones.filter((z) => z.page === i) as z (z.nom)}
								{@const c = correspondance(z.nom)}
								<button
									type="button"
									class="zone"
									class:reliee={c?.info}
									class:choisie={zoneChoisie === z.nom}
									style="left:{(z.x / z.largeurPage) * 100}%;top:{(z.y / z.hauteurPage) * 100}%;width:{(z.l / z.largeurPage) * 100}%;height:{(z.h / z.hauteurPage) * 100}%"
									title={c?.info ? `${info(c.info)?.nom}${c.ligne ? ` (ligne ${c.ligne})` : ''}` : libelleZone(z.nom)}
									aria-label={libelleZone(z.nom)}
									onclick={() => choisir(z.nom)}
								>
									{#if c?.ligne && z.type === 'texte'}<span>{c.ligne}</span>{/if}
								</button>
							{/each}
						</div>
					{/each}
				</div>

				<ul class="zones">
					{#each zones as z (z.nom)}
						{@const c = correspondance(z.nom)}
						{#if c}
							<li id="zone-{z.nom}" class:choisie={zoneChoisie === z.nom}>
								<button type="button" class="nom-zone" onclick={() => (zoneChoisie = z.nom)}>{libelleZone(z.nom)}</button>
								<select id="info-{z.nom}" aria-label="Information pour {libelleZone(z.nom)}" value={c.info ?? ''} onchange={(ev) => changerInfo(c, ev.currentTarget.value)} onfocus={() => (zoneChoisie = z.nom)}>
									<option value="">Rien</option>
									{#each groupes as g (g)}
										<optgroup label={g}>
											{#each INFOS.filter((x) => x.groupe === g && (z.type === 'case') === !!x.coche) as x (x.cle)}<option value={x.cle}>{x.nom}</option>{/each}
										</optgroup>
									{/each}
								</select>
								{#if c.info && info(c.info)?.ligne}
									<label class="ligne">Ligne <input type="number" min="1" max="50" bind:value={c.ligne} /></label>
								{/if}
							</li>
						{/if}
					{/each}
				</ul>
			</div>

			<div class="actions">
				<button type="button" class="lien danger" onclick={supprimer}>Supprimer</button>
				<span class="espace"></span>
				<button type="button" class="lien" onclick={() => (edition = null)}>Annuler</button>
				<button type="button" class="bouton" disabled={envoi || !edition.nom?.trim()} onclick={enregistrer}>Enregistrer</button>
			</div>
		</section>
	{/if}
{/if}

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	.liste {
		list-style: none;
		margin: 0 0 1rem;
		padding: 0;
	}
	.liste li {
		border-bottom: 1px solid var(--bord);
	}
	.ouvrir {
		width: 100%;
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		gap: 0.25rem 1rem;
		padding: 0.7rem 0;
		border: 0;
		background: transparent;
		font: inherit;
		color: var(--petrole);
		text-align: left;
		cursor: pointer;
	}
	.doux {
		color: var(--texte-doux);
	}
	.inactif {
		opacity: 0.6;
		pointer-events: none;
	}
	.entete {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 240px), 1fr));
		gap: 0 1rem;
	}
	.travail {
		display: grid;
		grid-template-columns: minmax(0, 1fr) minmax(260px, 340px);
		gap: 1rem;
		margin-top: 0.75rem;
		align-items: start;
	}
	@media (max-width: 900px) {
		.travail {
			grid-template-columns: 1fr;
		}
	}
	.apercu {
		display: flex;
		flex-direction: column;
		gap: 0.75rem;
	}
	.page {
		position: relative;
		border: 1px solid var(--bord);
	}
	.page canvas {
		display: block;
		width: 100%;
		height: auto;
	}
	.zone {
		position: absolute;
		padding: 0;
		border: 1.5px dashed var(--texte-doux);
		background: color-mix(in srgb, var(--carte) 30%, transparent);
		cursor: pointer;
		display: grid;
		place-items: center end;
		font-size: 0.65rem;
		color: var(--petrole);
	}
	.zone span {
		padding: 0 0.2rem;
	}
	.zone.reliee {
		border: 1.5px solid var(--citron);
		background: color-mix(in srgb, var(--citron) 25%, transparent);
	}
	.zone.choisie {
		outline: 3px solid var(--corail);
		outline-offset: 1px;
	}
	.zones {
		list-style: none;
		margin: 0;
		padding: 0;
		max-height: 75vh;
		overflow-y: auto;
	}
	.zones li {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.3rem 0.5rem;
		padding: 0.45rem 0.4rem;
		border-bottom: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
	}
	.zones li.choisie {
		background: var(--accent-clair);
	}
	.nom-zone {
		flex: 1 1 100%;
		border: 0;
		background: transparent;
		padding: 0;
		font: inherit;
		font-size: 0.8rem;
		color: var(--texte-doux);
		text-align: left;
		cursor: pointer;
	}
	.zones select {
		flex: 1;
		min-width: 0;
		padding: 0.35rem 0.45rem;
	}
	.ligne {
		display: flex;
		align-items: center;
		gap: 0.3rem;
		margin: 0;
		font-weight: 400;
		font-size: 0.85rem;
	}
	.ligne input {
		width: 3.5rem;
		padding: 0.3rem 0.4rem;
	}
	.actions {
		display: flex;
		align-items: center;
		gap: 0.75rem;
		margin-top: 1rem;
	}
	.espace {
		flex: 1;
	}
	.danger {
		color: var(--erreur);
	}
</style>
