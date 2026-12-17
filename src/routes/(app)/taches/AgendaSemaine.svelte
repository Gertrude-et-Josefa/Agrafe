<script>
	import { versChampJour } from '#lib/duree.js';
	import { nomEntreprise, nomClient, ref } from '#lib/referentiel.svelte.js';
	import { taches, estFaite, libelleTache, statutAffiche, statutChose } from '#lib/taches.svelte.js';

	/** @type {{ onouvrir: (t: any) => void, onouvrirChose?: (c: any) => void, ouverte?: string | null }} */
	let { onouvrir, onouvrirChose = () => {}, ouverte = null } = $props();

	// Tâches et choses à faire mêlées dans l'agenda
	/** @param {any} t */
	const deTache = (t) => ({ genre: 'tache', id: t.id, o: t, faite: estFaite(t), echeance: t.echeance });
	/** @param {any} c */
	const deChose = (c) => ({ genre: 'chose', id: c.id, o: c, faite: !!c.fait_le, echeance: c.echeance });
	const elements = $derived([...taches.liste.map(deTache), ...(taches.choses ?? []).filter((c) => !c.deleted_at).map(deChose)]);
	/** @param {any} e */
	const enRetardEl = (e) => !e.faite && !!e.echeance && e.echeance < auj;

	/** Décalage en semaines depuis la semaine en cours */
	let decalage = $state(0);

	/** Lundi de la semaine d'une date @param {Date} d */
	const lundi = (d) => {
		const x = new Date(d.getFullYear(), d.getMonth(), d.getDate());
		x.setDate(x.getDate() - ((x.getDay() + 6) % 7));
		return x;
	};
	const auj = versChampJour(new Date());

	const jours = $derived.by(() => {
		const debut = lundi(new Date());
		debut.setDate(debut.getDate() + 7 * decalage);
		const tous = Array.from({ length: 7 }, (_, i) => {
			const d = new Date(debut);
			d.setDate(d.getDate() + i);
			const cle = versChampJour(d);
			return { cle, date: d, liste: elements.filter((e) => e.echeance === cle).sort((a, b) => Number(a.faite) - Number(b.faite)) };
		});
		// le week-end n'apparaît que s'il porte des tâches
		return tous.filter((j, i) => i < 5 || j.liste.length);
	});

	const titre = $derived.by(() => {
		const a = jours[0].date;
		const b = jours[jours.length - 1].date;
		const fin = b.toLocaleDateString('fr-FR', { day: 'numeric', month: 'long', year: 'numeric' });
		const debut = a.toLocaleDateString('fr-FR', a.getMonth() === b.getMonth() ? { day: 'numeric' } : { day: 'numeric', month: 'long' });
		return `Du ${debut} au ${fin}`;
	});

	// Toujours visibles quand on regarde la semaine en cours
	const retard = $derived(elements.filter((e) => enRetardEl(e) && e.echeance < versChampJour(jours[0].date)).sort((a, b) => a.echeance.localeCompare(b.echeance)));
	const sans = $derived(taches.liste.filter((t) => !estFaite(t) && !t.echeance).map(deTache));
	const total = $derived(jours.reduce((s, j) => s + j.liste.length, 0));
	const faites = $derived(jours.reduce((s, j) => s + j.liste.filter((e) => e.faite).length, 0));

	/** Regroupe les éléments d'un jour par nom de tâche @param {any[]} liste */
	function groupes(liste) {
		/** @type {Map<string, { titre: string, chose: boolean, elements: any[] }>} */
		const m = new Map();
		for (const e of liste) {
			const titre = e.genre === 'chose' ? e.o.titre : libelleTache(e.o);
			const cle = `${e.genre}:${titre}`;
			if (!m.has(cle)) m.set(cle, { titre, chose: e.genre === 'chose', elements: [] });
			m.get(cle)?.elements.push(e);
		}
		return [...m.values()].sort((a, b) => Number(a.elements.every((e) => e.faite)) - Number(b.elements.every((e) => e.faite)));
	}
	/** @param {any} e */
	const lienFiche = (e) => {
		const ent = e.o.entreprise_id ? ref.entreprises.find((x) => x.id === e.o.entreprise_id) : null;
		const client = ent?.client_id ?? e.o.client_id;
		return client ? `/clients/${client}${ent ? `?onglet=${ent.id}` : ''}` : null;
	};
	/** Nom cliquable : ouvre la fenêtre de notes (la première non faite s'il y en a plusieurs) @param {any} g */
	function ouvrirGroupe(g) {
		const e = g.elements.find((/** @type {any} */ x) => !x.faite) ?? g.elements[0];
		if (e) e.genre === 'chose' ? onouvrirChose(e.o) : onouvrir(e.o);
	}
	/** @param {any} e */
	const statutDe = (e) => (e.genre === 'chose' ? statutChose(e.o) : statutAffiche(e.o));
	/** @param {any} e */
	const etat = (e) => (e.faite ? 'faite' : enRetardEl(e) ? 'retard' : statutDe(e).ton);
</script>

{#snippet ligne(/** @type {any} */ e)}
	<li class="ligne {etat(e)}" class:choisie={ouverte === e.id}>
		<span class="pastille" title={e.faite ? 'Faite' : enRetardEl(e) ? 'En retard' : statutDe(e).libelle}>
			{#if e.faite}<svg viewBox="0 0 24 24" width="12" height="12" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" /></svg>{/if}
		</span>
		{#if lienFiche(e)}
			<a class="client" href={lienFiche(e)}>{nomEntreprise(e.o.entreprise_id) || nomClient(e.o.client_id)}{#if e.o.complement}<small class="complement">{e.o.complement}</small>{/if}</a>
		{:else}
			<span class="client">{e.genre === 'chose' ? 'Sans client' : 'Sans entreprise'}</span>
		{/if}
		<button type="button" class="calepin" aria-label="Ouvrir {e.genre === 'chose' ? 'la chose à faire' : 'la tâche'}" title="Ouvrir" onclick={() => (e.genre === 'chose' ? onouvrirChose(e.o) : onouvrir(e.o))}>
			<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M7 3h8l4 4v14H7zM15 3v4h4M10 11h6M10 15h6" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" /></svg>
		</button>
	</li>
{/snippet}

{#snippet bloc(/** @type {any} */ g)}
	<div class="groupe" class:chose={g.chose}>
		<p class="groupe-titre">
			{#if g.chose}<span class="genre">Chose à faire</span>{/if}
			<button type="button" class="titre-lien" onclick={() => ouvrirGroupe(g)}>{g.titre}</button>
			{#if g.elements.length > 1}<span class="avancement">{g.elements.filter((/** @type {any} */ e) => e.faite).length}/{g.elements.length}</span>{/if}
		</p>
		<ul>
			{#each g.elements as e (e.genre + e.id)}{@render ligne(e)}{/each}
		</ul>
	</div>
{/snippet}

<div class="barre">
	<div class="filtres" role="group" aria-label="Semaine">
		<button type="button" class="filtre" aria-pressed={decalage === 0} onclick={() => (decalage = 0)}>Semaine en cours</button>
		<button type="button" class="filtre" aria-pressed={decalage === 1} onclick={() => (decalage = 1)}>Semaine prochaine</button>
	</div>
	<div class="navigation-semaine">
		<button type="button" class="fleche" aria-label="Semaine précédente" onclick={() => decalage--}>‹</button>
		<span class="titre-semaine">{titre}</span>
		<button type="button" class="fleche" aria-label="Semaine suivante" onclick={() => decalage++}>›</button>
		{#if total}<span class="compte">{faites}/{total}</span>{/if}
	</div>
</div>

{#if retard.length}
	<section class="bandeau retard-bandeau" aria-label="En retard">
		<h2>En retard</h2>
		<div class="bandeau-liste">
			{#each groupes(retard) as g (g.chose + g.titre)}{@render bloc(g)}{/each}
		</div>
	</section>
{/if}

<div class="semaine" style:--jours={jours.length}>
	{#each jours as j (j.cle)}
		<section class="jour" class:aujourdhui={j.cle === auj} class:passe={j.cle < auj} aria-label={j.date.toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' })}>
			<header>
				<span class="jour-nom">{j.date.toLocaleDateString('fr-FR', { weekday: 'short' })}</span>
				<span class="jour-num">{j.date.getDate()}</span>
			</header>
			<div class="jour-liste">
				{#each groupes(j.liste) as g (g.chose + g.titre)}{@render bloc(g)}{/each}
			</div>
		</section>
	{/each}
</div>

{#if sans.length}
	<section class="bandeau" aria-label="Sans échéance">
		<h2>Sans échéance</h2>
		<div class="bandeau-liste">
			{#each groupes(sans) as g (g.chose + g.titre)}{@render bloc(g)}{/each}
		</div>
	</section>
{/if}

<style>
	.barre {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		justify-content: space-between;
		gap: 0.75rem;
		margin-bottom: 1rem;
	}
	.filtres {
		display: inline-flex;
		padding: 0.25rem;
		gap: 0.25rem;
		border-radius: 999px;
		background: var(--gris-bleute);
	}
	.filtre {
		font: inherit;
		font-size: 0.9rem;
		border: 0;
		border-radius: 999px;
		padding: 0.4rem 0.9rem;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.filtre[aria-pressed='true'] {
		background: var(--carte);
		color: var(--petrole);
		font-weight: 600;
		box-shadow: 0 1px 3px rgb(3 45 50 / 0.12);
	}
	.navigation-semaine {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}
	.titre-semaine {
		font-family: var(--police-titre);
		font-weight: 700;
		color: var(--petrole);
		min-width: 12rem;
		text-align: center;
	}
	.fleche {
		width: 2rem;
		height: 2rem;
		border-radius: 50%;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		font-size: 1.2rem;
		line-height: 1;
		cursor: pointer;
	}
	.compte {
		font-size: 0.8rem;
		font-weight: 600;
		padding: 0.15rem 0.55rem;
		border-radius: 999px;
		background: var(--accent-clair);
		color: var(--petrole);
	}
	.semaine {
		display: grid;
		grid-template-columns: repeat(var(--jours), minmax(0, 1fr));
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
		overflow: hidden;
	}
	.jour {
		min-height: 22rem;
		border-left: 1px solid var(--bord);
		display: flex;
		flex-direction: column;
	}
	.jour:first-child {
		border-left: 0;
	}
	.jour.passe {
		background: color-mix(in srgb, var(--gris-bleute) 35%, transparent);
	}
	.jour header {
		display: flex;
		align-items: center;
		justify-content: space-between;
		padding: 0.6rem 0.7rem 0.4rem;
	}
	.jour-nom {
		font-size: 0.8rem;
		text-transform: capitalize;
		color: var(--texte-doux);
	}
	.jour-num {
		min-width: 1.8rem;
		height: 1.8rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		font-weight: 700;
		color: var(--petrole);
	}
	.aujourdhui .jour-num {
		background: var(--corail);
	}
	.jour-liste {
		display: flex;
		flex-direction: column;
		gap: 0.4rem;
		padding: 0 0.45rem 0.6rem;
	}
	.groupe {
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		padding: 0.5rem 0.55rem 0.4rem;
	}
	/* Choses à faire : leur propre couleur, pour les distinguer des tâches */
	.groupe.chose {
		background: color-mix(in srgb, var(--client-6) 16%, var(--carte));
		border-color: color-mix(in srgb, var(--client-6) 60%, var(--carte));
	}
	.groupe.chose .genre {
		color: color-mix(in srgb, var(--client-6) 55%, var(--petrole));
	}
	.groupe.chose .ligne.faite .pastille {
		background: var(--client-6);
		border-color: var(--client-6);
	}
	.groupe-titre {
		margin: 0 0 0.3rem;
		display: flex;
		flex-wrap: wrap;
		align-items: baseline;
		gap: 0.2rem 0.4rem;
		font-weight: 700;
		font-size: 0.88rem;
		line-height: 1.25;
		color: var(--petrole);
		overflow-wrap: anywhere;
	}
	.genre {
		flex-basis: 100%;
		font-size: 0.64rem;
		font-weight: 700;
		text-transform: uppercase;
		letter-spacing: 0.04em;
		color: var(--texte-doux);
	}
	.avancement {
		font-size: 0.7rem;
		font-weight: 600;
		padding: 0 0.4rem;
		border-radius: 999px;
		background: var(--accent-clair);
	}
	.groupe ul {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.ligne {
		display: flex;
		align-items: flex-start;
		gap: 0.4rem;
		padding: 0.15rem 0.1rem;
		border-radius: 6px;
	}
	.ligne.choisie {
		background: var(--accent-clair);
	}
	.pastille {
		flex: none;
		margin-top: 0.1rem;
		width: 1rem;
		height: 1rem;
		border-radius: 50%;
		display: grid;
		place-items: center;
		border: 1.5px solid var(--bord);
		color: var(--petrole);
	}
	.ligne.faite .pastille {
		background: var(--citron);
		border-color: var(--citron);
	}
	.ligne.retard .pastille {
		border-color: var(--corail);
		background: color-mix(in srgb, var(--corail) 25%, transparent);
	}
	.ligne.en_cours .pastille {
		border-color: #8aa6ea;
	}
	.ligne.en_attente .pastille {
		border-color: var(--corail);
	}
	.client {
		flex: 1;
		min-width: 0;
		font-size: 0.82rem;
		color: var(--petrole);
		line-height: 1.25;
		text-decoration: none;
		overflow-wrap: break-word;
	}
	a.client:hover {
		text-decoration: underline;
	}
	.ligne.faite .client {
		color: var(--texte-doux);
	}
	.complement {
		margin-left: 0.35em;
		color: var(--texte-doux);
		font-size: 0.9em;
	}
	.calepin {
		flex: none;
		margin-top: -0.2rem;
		display: grid;
		place-items: center;
		width: 1.6rem;
		height: 1.6rem;
		border: 0;
		border-radius: 6px;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.calepin:hover {
		background: var(--gris-bleute);
		color: var(--petrole);
	}
	.bandeau {
		margin: 0 0 1rem;
		padding: 0.75rem 1rem 0.9rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		background: var(--carte);
	}
	.bandeau:last-child {
		margin: 1rem 0 0;
	}
	.retard-bandeau {
		border-color: var(--corail);
	}
	.bandeau h2 {
		margin: 0 0 0.6rem;
		font-size: 1rem;
	}
	.bandeau-liste {
		display: grid;
		grid-template-columns: repeat(auto-fill, minmax(min(100%, 200px), 1fr));
		gap: 0.5rem;
	}
	@media (max-width: 800px) {
		.semaine {
			grid-template-columns: 1fr;
		}
		.jour {
			min-height: 0;
			border-left: 0;
			border-top: 1px solid var(--bord);
		}
		.jour:first-child {
			border-top: 0;
		}
		.jour header {
			justify-content: flex-start;
			gap: 0.5rem;
		}
		.jour-liste:empty {
			display: none;
		}
		.titre-semaine {
			min-width: 0;
		}
	}
	.titre-lien {
		padding: 0;
		border: 0;
		background: none;
		font: inherit;
		color: inherit;
		text-align: left;
		cursor: pointer;
	}
	.titre-lien:hover,
	.titre-lien:focus-visible {
		text-decoration: underline;
	}
</style>
