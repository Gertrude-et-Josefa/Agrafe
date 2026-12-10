<script>
	import { versChampJour } from '#lib/duree.js';
	import { nomEntreprise } from '#lib/referentiel.svelte.js';
	import { taches, estFaite, enRetard, libelleTache, statutAffiche } from '#lib/taches.svelte.js';

	/** @type {{ onouvrir: (t: any) => void, ouverte?: string | null }} */
	let { onouvrir, ouverte = null } = $props();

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
			return { cle, date: d, liste: taches.liste.filter((t) => t.echeance === cle).sort((a, b) => Number(estFaite(a)) - Number(estFaite(b))) };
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
	const retard = $derived(taches.liste.filter((t) => enRetard(t) && t.echeance < versChampJour(jours[0].date)).sort((a, b) => a.echeance.localeCompare(b.echeance)));
	const sans = $derived(taches.liste.filter((t) => !estFaite(t) && !t.echeance));
	const total = $derived(jours.reduce((s, j) => s + j.liste.length, 0));
	const faites = $derived(jours.reduce((s, j) => s + j.liste.filter(estFaite).length, 0));

	/** @param {any} t */
	const etat = (t) => (estFaite(t) ? 'faite' : enRetard(t) ? 'retard' : statutAffiche(t).ton);
</script>

{#snippet carte(/** @type {any} */ t)}
	<button type="button" class="tache {etat(t)}" class:choisie={ouverte === t.id} onclick={() => onouvrir(t)}>
		<span class="ent">{nomEntreprise(t.entreprise_id) || 'Sans entreprise'}</span>
		<span class="nom">{libelleTache(t)}</span>
		<span class="etat">{#if estFaite(t)}✓ Faite{:else}{statutAffiche(t).libelle}{/if}</span>
	</button>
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
			{#each retard as t (t.id)}{@render carte(t)}{/each}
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
				{#each j.liste as t (t.id)}{@render carte(t)}{/each}
			</div>
		</section>
	{/each}
</div>

{#if sans.length}
	<section class="bandeau" aria-label="Sans échéance">
		<h2>Sans échéance</h2>
		<div class="bandeau-liste">
			{#each sans as t (t.id)}{@render carte(t)}{/each}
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
	.tache {
		display: flex;
		flex-direction: column;
		align-items: flex-start;
		gap: 0.1rem;
		width: 100%;
		text-align: left;
		font: inherit;
		padding: 0.5rem 0.6rem;
		border: 1px solid var(--bord);
		border-left: 4px solid var(--citron);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
		transition:
			box-shadow 0.15s,
			transform 0.15s;
	}
	.tache:hover {
		box-shadow: 0 4px 12px rgb(3 45 50 / 0.1);
		transform: translateY(-1px);
	}
	.tache.choisie {
		outline: 2px solid var(--petrole);
		outline-offset: 1px;
	}
	.tache.faite {
		background: var(--accent-clair);
		border-left-color: var(--accent-clair);
	}
	.tache.faite .ent,
	.tache.faite .nom {
		opacity: 0.75;
	}
	.tache.retard {
		background: #fbe9e2;
		border-left-color: var(--corail);
	}
	.tache.en_cours {
		border-left-color: #8aa6ea;
	}
	.tache.en_attente {
		border-left-color: var(--corail);
	}
	.ent {
		font-weight: 700;
		font-size: 0.88rem;
		line-height: 1.25;
		overflow-wrap: anywhere;
	}
	.nom {
		font-size: 0.82rem;
		line-height: 1.25;
		overflow-wrap: anywhere;
	}
	.etat {
		margin-top: 0.2rem;
		font-size: 0.72rem;
		font-weight: 600;
		color: var(--texte-doux);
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
	@media (prefers-reduced-motion: reduce) {
		.tache {
			transition: none;
		}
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
</style>
