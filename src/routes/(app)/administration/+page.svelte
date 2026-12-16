<script>
	import { supabase } from '#lib/supabase.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { chargerEspaces } from '#lib/espace.svelte.js';

	/** Packs régionaux activés espace par espace, par l'administratrice. */
	/** @type {any[]} */
	let listeEspaces = $state([]);
	/** @type {any[]} */
	let packs = $state([]);
	let erreur = $state('');
	let pret = $state(false);

	$effect(() => {
		Promise.all([supabase.rpc('espaces_administration'), supabase.from('packs').select('code, nom, vignobles').order('code')]).then(([e, p]) => {
			const err = e.error ?? p.error;
			if (err) erreur = messageErreur(err);
			else {
				listeEspaces = e.data ?? [];
				packs = p.data ?? [];
			}
			pret = true;
		});
	});

	/** @param {any} esp @param {string} code @param {boolean} coche */
	async function basculer(esp, code, coche) {
		erreur = '';
		const avant = esp.packs ?? [];
		const apres = coche ? [...new Set([...avant, code])] : avant.filter((/** @type {string} */ c) => c !== code);
		esp.packs = apres;
		const { error } = await supabase.rpc('definir_packs', { p_espace: esp.id, p_packs: apres });
		if (error) {
			esp.packs = avant;
			erreur = messageErreur(error);
		} else chargerEspaces();
	}
</script>

<h1>Espaces et packs</h1>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}

{#if pret && !erreur}
	<section class="carte">
		<h2>Packs</h2>
		<ul class="espaces">
			{#each listeEspaces as e (e.id)}
				<li>
					<div class="nom">
						<strong>{e.nom}</strong>
						<small>{e.type === 'prestataire' ? 'Prestataire' : 'Entreprise'}{e.pack === 'viticole' ? ' · viticole' : ''}</small>
					</div>
					<div class="cases">
						{#each packs as p (p.code)}
							<label>
								<input type="checkbox" checked={(e.packs ?? []).includes(p.code)} onchange={(ev) => basculer(e, p.code, ev.currentTarget.checked)} />
								{p.nom} ({p.code})
							</label>
						{/each}
					</div>
				</li>
			{:else}
				<li class="vide">Aucun espace.</li>
			{/each}
		</ul>
	</section>
{/if}

<style>
	.carte {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem 1.25rem;
	}
	h2 {
		margin: 0 0 0.5rem;
		font-family: var(--police-titre);
		font-size: 1.4rem;
	}
	.espaces {
		list-style: none;
		margin: 0;
		padding: 0;
	}
	.espaces li {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.5rem 1rem;
		padding: 0.6rem 0;
		border-bottom: 1px solid var(--bord);
	}
	.nom {
		display: flex;
		flex-direction: column;
	}
	small,
	.vide {
		color: var(--texte-doux);
		font-size: 0.85rem;
	}
	.cases {
		display: flex;
		flex-wrap: wrap;
		gap: 0.75rem;
	}
	.cases label {
		display: flex;
		align-items: center;
		gap: 0.35rem;
	}
</style>
