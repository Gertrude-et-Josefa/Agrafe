<script>
	import Chargement from '#lib/Chargement.svelte';
	import StatutTemps from '#lib/StatutTemps.svelte';
	import ChoixCreation from '#lib/ChoixCreation.svelte';
	import TempsFormulaire from '#lib/TempsFormulaire.svelte';

	const MENTION = 'Application Agrafe créée et éditée par Gertrude & Josefa';
	import { supabase } from '#lib/supabase.js';
	import { espaces, espaceActif } from '#lib/espace.svelte.js';
	import { ref, nomClient, nomProjet, projetsDuClient, nomEntreprise, nomAffiche } from '#lib/referentiel.svelte.js';
	import { fabriquerPdf, remettre, sansImpression } from '#lib/pdfRapport.js';
	import { secondes, minutesArrondies, hm, hms, heure, jour, decimales, versChampJour } from '#lib/duree.js';
	import { messageErreur } from '#lib/erreurs.js';
	import { page } from '$app/state';

	// --- Filtres (par défaut : le mois en cours) ---
	const auj = new Date();
	// Lien depuis une fiche client : ?client=…&du=…&au=…
	const demande = page.url.searchParams;
	let du = $state(demande.get('du') ?? versChampJour(new Date(auj.getFullYear(), auj.getMonth(), 1)));
	let au = $state(demande.get('au') ?? versChampJour(new Date(auj.getFullYear(), auj.getMonth() + 1, 0)));
	let clientId = $state(demande.get('client') ?? '');
	let projetId = $state('');
	let entrepriseId = $state('');
	let etiquetteId = $state('');
	// Statuts précis cochés (aucun coché : tous les statuts)
	const STATUTS = [
		['a_facturer', 'À facturer'],
		['facture_non_paye', 'Facturé, non payé'],
		['facture_paye', 'Facturé, payé'],
		['paye_non_facture', 'Payé, non facturé'],
		['non_facturable', 'Non facturable']
	];
	/** @param {any} t */
	const cleStatut = (t) =>
		!t.facturable ? 'non_facturable' : t.facture && t.paye ? 'facture_paye' : t.facture ? 'facture_non_paye' : t.paye ? 'paye_non_facture' : 'a_facturer';
	/** @type {string[]} */
	let statuts = $state([]);
	let menuStatuts = $state(false);
	const libelleStatuts = $derived(
		!statuts.length ? 'Tous' : statuts.length === 1 ? (STATUTS.find(([c]) => c === statuts[0])?.[1] ?? '') : `${statuts.length} statuts`
	);
	let filtresOuverts = $state(false);
	let nbFiltres = $derived([clientId, entrepriseId, projetId, etiquetteId].filter(Boolean).length + (statuts.length ? 1 : 0));

	/** @type {any[]} */
	let temps = $state([]);
	/** @type {Set<string>} */
	let selection = $state(new Set());
	let erreur = $state('');
	let info = $state('');
	let chargement = $state(false);
	/** @type {{ libelle: string, valeurs: Record<string, boolean> } | null} */
	let confirmation = $state(null);

	let pas = $derived(ref.reglages.arrondi_minutes ?? 15);

	/** @type {['jour' | 'semaine' | 'mois' | 'precedent' | 'annee', string][]} */
	const PERIODES = [
		['jour', "Aujourd'hui"],
		['semaine', 'Cette semaine'],
		['mois', 'Ce mois'],
		['precedent', 'Mois dernier'],
		['annee', 'Cette année']
	];

	/** La pastille allumée correspond aux dates choisies */
	let periodeActive = $derived(
		PERIODES.map(([cle]) => cle).find((cle) => {
			const [d, a] = bornes(cle);
			return d === du && a === au;
		}) ?? null
	);

	/** Remet la période sur le mois en cours et vide tous les filtres */
	function reinitialiser() {
		periode('mois');
		clientId = '';
		entrepriseId = '';
		projetId = '';
		etiquetteId = '';
		statuts = [];
	}

	/**
	 * Flèches : période précédente (-1) ou suivante (+1), de même nature.
	 * Mois entiers (mois, année, trimestre…) : de mois en mois ; sinon du même nombre de jours.
	 * @param {number} sens
	 */
	function decaler(sens) {
		const d = new Date(`${du}T00:00:00`);
		const a = new Date(`${au}T00:00:00`);
		if (isNaN(d.getTime()) || isNaN(a.getTime())) return;
		const finDeMois = new Date(a.getFullYear(), a.getMonth() + 1, 0).getDate() === a.getDate();
		if (d.getDate() === 1 && finDeMois) {
			const mois = (a.getFullYear() - d.getFullYear()) * 12 + a.getMonth() - d.getMonth() + 1;
			du = versChampJour(new Date(d.getFullYear(), d.getMonth() + sens * mois, 1));
			au = versChampJour(new Date(a.getFullYear(), a.getMonth() + sens * mois + 1, 0));
		} else {
			const jours = Math.round((a.getTime() - d.getTime()) / 86400000) + 1;
			du = versChampJour(new Date(d.getFullYear(), d.getMonth(), d.getDate() + sens * jours));
			au = versChampJour(new Date(a.getFullYear(), a.getMonth(), a.getDate() + sens * jours));
		}
	}

	/** @param {'jour' | 'semaine' | 'mois' | 'precedent' | 'annee'} p */
	function periode(p) {
		[du, au] = bornes(p);
	}

	/** @param {'jour' | 'semaine' | 'mois' | 'precedent' | 'annee'} p @returns {[string, string]} */
	function bornes(p) {
		let du, au;
		const d = new Date();
		const a = d.getFullYear();
		const m = d.getMonth();
		if (p === 'jour') {
			du = au = versChampJour(d);
		} else if (p === 'semaine') {
			const lundi = new Date(a, m, d.getDate() - ((d.getDay() + 6) % 7));
			du = versChampJour(lundi);
			au = versChampJour(new Date(lundi.getFullYear(), lundi.getMonth(), lundi.getDate() + 6));
		} else if (p === 'mois') {
			du = versChampJour(new Date(a, m, 1));
			au = versChampJour(new Date(a, m + 1, 0));
		} else if (p === 'precedent') {
			du = versChampJour(new Date(a, m - 1, 1));
			au = versChampJour(new Date(a, m, 0));
		} else {
			du = versChampJour(new Date(a, 0, 1));
			au = versChampJour(new Date(a, 11, 31));
		}
		return [du, au];
	}

	async function charger() {
		if (!espaces.actifId) return;
		chargement = true;
		erreur = '';
		const debut = new Date(`${du}T00:00:00`);
		const fin = new Date(`${au}T00:00:00`);
		fin.setDate(fin.getDate() + 1);
		let requete = supabase
			.from('temps')
			.select('*, temps_etiquettes(etiquette_id)')
			.eq('espace_id', espaces.actifId)
			.is('deleted_at', null)
			.not('fin', 'is', null)
			.gte('debut', debut.toISOString())
			.lt('debut', fin.toISOString())
			.order('debut');
		if (clientId) requete = requete.eq('client_id', clientId);
		if (projetId) requete = requete.eq('projet_id', projetId);
		if (entrepriseId) requete = requete.eq('entreprise_id', entrepriseId);
		const { data, error } = await requete;
		chargement = false;
		if (error) {
			erreur = messageErreur(error);
			return;
		}
		temps = (data ?? []).filter(
			(t) =>
				(!etiquetteId || (t.temps_etiquettes ?? []).some((x) => x.etiquette_id === etiquetteId)) &&
				(!statuts.length || statuts.includes(cleStatut(t)))
		);
		// Tous les temps du filtre sont cochés par défaut
		selection = new Set(temps.map((t) => t.id));
	}

	$effect(() => {
		espaces.actifId;
		du;
		au;
		clientId;
		projetId;
		entrepriseId;
		etiquetteId;
		statuts.length;
		charger();
	});

	/** @param {any} t */
	const duree = (t) => secondes(t.debut, t.fin);
	/** Chaque temps garde sa durée exacte ; seul le total est arrondi. @param {any[]} liste */
	const totalArrondi = (liste) => minutesArrondies(liste.reduce((s, t) => s + duree(t), 0), pas);
	/** @param {any} t */
	const etiquettesDe = (t) => (t.temps_etiquettes ?? []).map((x) => ref.etiquettes.find((e) => e.id === x.etiquette_id)).filter(Boolean);
	/** @param {any} t */

	// Le rapport (totaux, PDF, Excel) ne reprend que les temps cochés ; rien de coché : tout
	let rapportTemps = $derived(selection.size ? temps.filter((t) => selection.has(t.id)) : temps);
	let totalMinutes = $derived(totalArrondi(rapportTemps));
	let totalFacturable = $derived(totalArrondi(rapportTemps.filter((t) => t.facturable)));
	let totalFacture = $derived(totalArrondi(rapportTemps.filter((t) => t.facturable && t.facture)));
	let totalResteAFacturer = $derived(totalArrondi(rapportTemps.filter((t) => t.facturable && !t.facture)));

	/** Synthèse par client : heures, étiquettes, montant estimé */
	/** Libellé d'un temps : « Entreprise - Client » quand l'entreprise est précisée @param {any} t */
	const libelleClient = (t) => {
		const ent = nomEntreprise(t.entreprise_id);
		const cli = nomClient(t.client_id) || 'Sans client';
		return ent ? `${ent} - ${cli}` : cli;
	};
	/** Colonne Client : toujours là sans filtre client ou entreprise, sinon seulement si plusieurs */
	let libellesVaries = $derived((!clientId && !entrepriseId) || new Set(rapportTemps.map(libelleClient)).size > 1);

	/** Entreprises proposées dans le filtre : celles du client choisi, sinon toutes */
	let entreprisesFiltre = $derived(
		ref.entreprises
			.filter((e) => !clientId || e.client_id === clientId)
			.map((e) => ({ id: e.id, libelle: e.nom }))
			.sort((a, b) => a.libelle.localeCompare(b.libelle))
	);

	let parClient = $derived.by(() => {
		/** @type {Map<string, any>} */
		const m = new Map();
		for (const t of rapportTemps) {
			const cle = `${t.client_id ?? ''}|${nomAffiche(t)}`;
			if (!m.has(cle)) {
				const c = ref.clients.find((x) => x.id === t.client_id);
				m.set(cle, { cle, nom: nomAffiche(t), sec: 0, secFact: 0, etiquettes: new Map(), taux: c?.taux_horaire ?? ref.reglages.taux_horaire, distance: Number(c?.distance_ar_km || 0), deplacements: 0 });
			}
			const ligne = m.get(cle);
			ligne.sec += duree(t);
			if ((t.temps_etiquettes ?? []).some((x) => ref.etiquettes.find((e) => e.id === x.etiquette_id)?.compte_deplacement)) ligne.deplacements += 1;
			if (t.facturable) ligne.secFact += duree(t);
			for (const { etiquette_id } of t.temps_etiquettes ?? []) {
				const nom = ref.etiquettes.find((e) => e.id === etiquette_id)?.nom;
				if (nom) ligne.etiquettes.set(nom, (ligne.etiquettes.get(nom) ?? 0) + 1);
			}
		}
		return [...m.values()]
			.map((l) => ({ ...l, minutes: minutesArrondies(l.sec, pas), facturables: minutesArrondies(l.secFact, pas) }))
			.sort((a, b) => a.nom.localeCompare(b.nom));
	});

	/** Sur le PDF, la colonne Statut n'apparaît que si les temps n'ont pas tous le même statut */
	let statutsVaries = $derived(new Set(rapportTemps.map((t) => `${t.facturable}${t.facture}${t.paye}`)).size > 1);
	// Sur le relevé remis au client : seuls les temps non facturables sont signalés, comme « Offert »
	let avecOffert = $derived(rapportTemps.some((t) => !t.facturable));
	// Colonnes vides : on ne les montre pas
	let avecProjet = $derived(rapportTemps.some((t) => nomProjet(t.projet_id)));
	let avecDescription = $derived(rapportTemps.some((t) => (t.note ?? '').trim() || etiquettesDe(t).length));
	let avecEtiquettesClient = $derived(parClient.some((l) => listeEtiquettes(l.etiquettes)));
	let avecHeuresParClient = $derived(parClient.length > 1 || (!clientId && !entrepriseId));
	// Remise à appliquer sur la facture : part du temps réalisé qui n'est pas facturée
	let remise = $derived(totalMinutes > 0 && totalFacturable < totalMinutes ? ((totalMinutes - totalFacturable) / totalMinutes) * 100 : 0);

	let avecDeplacements = $derived(parClient.some((l) => l.deplacements > 0));

	let avecTaux = $derived(parClient.some((l) => l.taux));

	/**
	 * Montant d'une partie des temps : durée arrondie par client × taux du client (ou taux général).
	 * @param {(t: any) => boolean} garder @returns {number | null}
	 */
	function montantDe(garder) {
		if (!avecTaux) return null;
		/** @type {Map<string, { sec: number, taux: number }>} */
		const m = new Map();
		for (const t of rapportTemps) {
			if (!garder(t)) continue;
			const cle = `${t.client_id ?? ''}|${nomAffiche(t)}`;
			let ligne = m.get(cle);
			if (!ligne) {
				const c = ref.clients.find((x) => x.id === t.client_id);
				ligne = { sec: 0, taux: Number(c?.taux_horaire ?? ref.reglages.taux_horaire ?? 0) };
				m.set(cle, ligne);
			}
			ligne.sec += duree(t);
		}
		return [...m.values()].reduce((s, l) => s + (minutesArrondies(l.sec, pas) / 60) * l.taux, 0);
	}
	let montantFacturable = $derived(montantDe((t) => t.facturable));
	let montantFacture = $derived(montantDe((t) => t.facturable && t.facture));
	let montantPaye = $derived(montantDe((t) => t.facturable && t.paye));
	let montantAFacturer = $derived(montantDe((t) => t.facturable && !t.facture));
	/** @param {number | null} v */
	const euros = (v) =>
		v === null ? '–' : v.toLocaleString('fr-FR', { style: 'currency', currency: 'EUR', maximumFractionDigits: 0 });

	/** @param {Map<string, number>} m */
	const listeEtiquettes = (m) =>
		[...m.entries()]
			.sort((a, b) => a[0].localeCompare(b[0]))
			.map(([nom, n]) => `${nom} (${n})`)
			.join(', ');

	let selectionnes = $derived(temps.filter((t) => selection.has(t.id)));
	let minutesSelection = $derived(totalArrondi(selectionnes));
	let toutCoche = $derived(temps.length > 0 && selection.size === temps.length);

	/** @param {string} id */
	function basculer(id) {
		const s = new Set(selection);
		s.has(id) ? s.delete(id) : s.add(id);
		selection = s;
	}
	function basculerTout() {
		selection = toutCoche ? new Set() : new Set(temps.map((t) => t.id));
	}

	/** @typedef {{ titre: string, libelle: string, valeurs: Record<string, boolean> }} Action */
	let menuStatut = $state(false);
	/** @type {{ temps: any, etiquettes: string[] } | null} */
	let edition = $state(null);
	/** @param {Action} a */
	function choisir(a) {
		menuStatut = false;
		confirmation = a;
	}
	/**
	 * Statut principal, puis sous-statuts d'un temps facturable.
	 * Choisir « Facturé » ou « Payé » rend aussi le temps facturable.
	 * @type {{ nom: string, oui: Action, non: Action }[]}
	 */
	const GROUPES = [
		{
			nom: 'Facturable',
			oui: { titre: 'Facturable', libelle: 'facturables', valeurs: { facturable: true } },
			non: { titre: 'Non facturable', libelle: 'non facturables', valeurs: { facturable: false, facture: false, paye: false } }
		},
		{
			nom: 'Facturé',
			oui: { titre: 'Facturé', libelle: 'facturés', valeurs: { facturable: true, facture: true } },
			non: { titre: 'Non facturé', libelle: 'non facturés', valeurs: { facture: false } }
		},
		{
			nom: 'Payé',
			oui: { titre: 'Payé', libelle: 'payés', valeurs: { facturable: true, paye: true } },
			non: { titre: 'Non payé', libelle: 'non payés', valeurs: { paye: false } }
		}
	];

	/** Bascule directe d'un sous-statut sur une ligne @param {any} t @param {Record<string, boolean>} champs */
	/** Sous-statuts mis de côté quand on passe en non facturable, rendus si on revient à facturable */
	const memoire = new Map();
	async function changerStatut(t, champs) {
		erreur = '';
		if (champs.facturable === false) memoire.set(t.id, { facture: t.facture, paye: t.paye });
		if (champs.facturable === true && memoire.has(t.id)) {
			champs = { ...champs, ...memoire.get(t.id) };
			memoire.delete(t.id);
		}
		const { error } = await supabase.from('temps').update(champs).eq('id', t.id);
		if (error) erreur = messageErreur(error);
		else Object.assign(t, champs);
	}

	async function appliquer() {
		if (!confirmation) return;
		const ids = [...selection];
		const { error } = await supabase.from('temps').update(confirmation.valeurs).in('id', ids);
		const libelle = confirmation.libelle;
		confirmation = null;
		if (error) {
			erreur = messageErreur(error);
			return;
		}
		info = `${ids.length} temps marqués comme ${libelle}.`;
		await charger();
	}

	/** Export tableur (CSV lisible par Excel) */
	function exporterCSV() {
		const lignes = [
			['Date', 'Début', 'Fin', 'Client', 'Entreprise', 'Projet', 'Description', 'Étiquettes', 'Durée (h)', 'Facturable', 'Facturé', 'Payé']
		];
		for (const t of rapportTemps) {
			lignes.push([
				jour(t.debut),
				heure(t.debut),
				heure(t.fin),
				nomClient(t.client_id),
				nomEntreprise(t.entreprise_id),
				nomProjet(t.projet_id),
				t.note ?? '',
				etiquettesDe(t).map((e) => e.nom).join(', '),
				decimales(duree(t) / 60),
				t.facturable ? 'oui' : 'non',
				t.facture ? 'oui' : 'non',
				t.paye ? 'oui' : 'non'
			]);
		}
		lignes.push([], [MENTION]);
		const csv = lignes.map((l) => l.map((v) => `"${String(v).replaceAll('"', '""')}"`).join(';')).join('\r\n');
		const blob = new Blob(['﻿' + csv], { type: 'text/csv;charset=utf-8' });
		const a = document.createElement('a');
		a.href = URL.createObjectURL(blob);
		a.download = `rapport-temps-${du}-au-${au}.csv`;
		a.click();
		URL.revokeObjectURL(a.href);
	}

	// Nom proposé à l'enregistrement : Suivi des temps « client » au date d'extraction
	const nomExport = $derived.by(() => {
		const client = titreClient;
		const auj = new Date().toLocaleDateString('fr-FR').replaceAll('/', '-');
		return `Suivi des temps ${client || 'tous les clients'} au ${auj}`.replace(/[\\/:*?"<>|]+/g, '-');
	});

	let pdfEnCours = $state(false);
	async function exporterPDF() {
		// Ordinateur et Android : le navigateur propose « Enregistrer au format PDF » (mise en page d'impression).
		// iPhone et iPad : pas d'impression dans l'appli installée, le PDF est fabriqué ici puis partagé.
		if (!sansImpression()) {
			const avant = document.title;
			document.title = nomExport;
			window.addEventListener('afterprint', () => (document.title = avant), { once: true });
			window.print();
			return;
		}
		pdfEnCours = true;
		erreur = '';
		try {
			const avecHeuresClient = parClient.length > 1 || (!clientId && !entrepriseId);
			const dateFr = (/** @type {string} */ d) => new Date(`${d}T00:00:00`).toLocaleDateString('fr-FR');
			const entetes = ['Date', 'Horaires', ...(libellesVaries ? ['Client'] : []), ...(avecProjet ? ['Projet'] : []), ...(avecDescription ? ['Description'] : []), 'Durée', ...(avecOffert ? [''] : [])];
			const fichier = await fabriquerPdf({
				emetteur: espaceActif()?.nom ?? '',
				titre: 'Relevé de temps',
				sousTitre: `${titreClient}${projetId ? ` · #${nomProjet(projetId)}` : ''}`,
				periode: `Du ${dateFr(du)} au ${dateFr(au)}`,
				heures: [
					['Réalisé', `${hm(totalMinutes)}  (${decimales(totalMinutes)} h)`],
					...(totalMinutes > totalFacturable ? [/** @type {[string, string]} */ (['Offert', `${hm(totalMinutes - totalFacturable)}  (${decimales(totalMinutes - totalFacturable)} h)`])] : [])
				],
				parClient: parClient.length && (avecHeuresClient || avecEtiquettesClient)
					? {
							entetes: ['Client', ...(avecHeuresClient ? ['Heures'] : []), ...(avecEtiquettesClient ? ['Étiquettes'] : [])],
							lignes: parClient.map((l) => [l.nom, ...(avecHeuresClient ? [`${hm(l.minutes)}  (${decimales(l.minutes)} h)`] : []), ...(avecEtiquettesClient ? [listeEtiquettes(l.etiquettes)] : [])])
						}
					: null,
				detail: {
					entetes,
					colonneDuree: entetes.indexOf('Durée'),
					total: `${hm(totalMinutes)}  (${decimales(totalMinutes)} h)`,
					lignes: rapportTemps.map((t) => {
						const etiq = etiquettesDe(t).map((e) => e.nom).join(', ');
						return [
							jour(t.debut),
							`${heure(t.debut)}–${heure(t.fin)}`,
							...(libellesVaries ? [nomAffiche(t)] : []),
							...(avecProjet ? [nomProjet(t.projet_id) ? `#${nomProjet(t.projet_id)}` : ''] : []),
							...(avecDescription ? [{ note: t.note ?? '', etiquettes: etiq }] : []),
							hms(duree(t)),
							...(avecOffert ? [t.facturable ? '' : 'Offert'] : [])
						];
					})
				},
				nomFichier: `${nomExport}.pdf`
			});
			await remettre(fichier);
		} catch (e) {
			erreur = 'Le PDF n\'a pas pu être créé.';
		} finally {
			pdfEnCours = false;
		}
	}

	// Titre du relevé : le nom de l'entreprise (le client seulement s'il n'y a pas d'entreprise)
	let titreClient = $derived.by(() => {
		if (entrepriseId) return nomEntreprise(entrepriseId) || '';
		const ents = [...new Set(rapportTemps.map((t) => nomEntreprise(t.entreprise_id)).filter(Boolean))];
		if (ents.length) return ents.join(', ');
		if (clientId) return nomClient(clientId);
		const clis = [...new Set(rapportTemps.map((t) => nomClient(t.client_id)).filter(Boolean))];
		return clis.length === 1 ? clis[0] : 'Tous les clients';
	});
</script>

<div class="entete no-print">
	<h1>Rapport</h1>
	<div class="exports">
		<button class="bouton secondaire" onclick={exporterCSV} disabled={!rapportTemps.length}>Exporter en Excel</button>
		<button class="bouton" onclick={exporterPDF} disabled={!temps.length || pdfEnCours}>{pdfEnCours ? 'PDF…' : 'Exporter en PDF'}</button>
	</div>
</div>

<section class="filtres no-print" aria-label="Filtres">
	<div class="ligne-periode">
		<div class="dates">
			<button type="button" class="fleche" aria-label="Période précédente" onclick={() => decaler(-1)}>←</button>
			<label for="f-du">Du</label>
			<input id="f-du" type="date" bind:value={du} />
			<label for="f-au">au</label>
			<input id="f-au" type="date" bind:value={au} />
			<button type="button" class="fleche" aria-label="Période suivante" onclick={() => decaler(1)}>→</button>
		</div>
		<button type="button" class="deplier" aria-expanded={filtresOuverts} aria-controls="filtres-detail" onclick={() => (filtresOuverts = !filtresOuverts)}>
			Filtres{#if nbFiltres}<span class="compte">{nbFiltres}</span>{/if} <span aria-hidden="true">{filtresOuverts ? '▴' : '▾'}</span>
		</button>
	</div>
	<div id="filtres-detail" hidden={!filtresOuverts}>
	<div class="periode">
		<div class="pastilles" role="group" aria-label="Période">
			{#each PERIODES as [cle, libelle] (cle)}
				<button type="button" aria-pressed={periodeActive === cle} onclick={() => periode(cle)}>{libelle}</button>
			{/each}
			<button type="button" class="reinitialiser" onclick={reinitialiser}>Réinitialiser</button>
		</div>
	</div>
	<div class="criteres">
	<div>
		<label for="f-client">Client</label>
		<ChoixCreation
			id="f-client"
			bind:value={clientId}
			vide="Tous"
			options={ref.clients.map((c) => ({ id: c.id, libelle: c.nom, detail: ref.entreprises.filter((e) => e.client_id === c.id).map((e) => e.nom).join(', ') }))}
			onchoix={() => ((projetId = ''), (entrepriseId = ''))}
		/>
	</div>
	{#if ref.entreprises.length}
		<div>
			<label for="f-entreprise">Entreprise</label>
			<ChoixCreation id="f-entreprise" bind:value={entrepriseId} vide="Toutes" options={entreprisesFiltre} />
		</div>
	{/if}
	<div>
		<label for="f-projet">Projet</label>
		<select id="f-projet" bind:value={projetId} disabled={!clientId}>
			<option value="">Tous</option>
			{#each projetsDuClient(clientId) as p (p.id)}<option value={p.id}>#{p.nom}</option>{/each}
		</select>
	</div>
	<div>
		<label for="f-etiquette">Étiquette</label>
		<select id="f-etiquette" bind:value={etiquetteId}>
			<option value="">Toutes</option>
			{#each ref.etiquettes as e (e.id)}<option value={e.id}>{e.nom}</option>{/each}
		</select>
	</div>
	<div>
		<label for="f-statut">Statut</label>
		<div class="multi">
			<button type="button" id="f-statut" class="multi-bouton" aria-expanded={menuStatuts} onclick={() => (menuStatuts = !menuStatuts)}>
				<span>{libelleStatuts}</span><span aria-hidden="true">▾</span>
			</button>
			{#if menuStatuts}
				<div class="voile" role="presentation" onclick={() => (menuStatuts = false)}></div>
				<div class="multi-liste" role="group" aria-label="Statuts">
					{#each STATUTS as [cle, libelle] (cle)}
						<label class="multi-choix">
							<input
								type="checkbox"
								checked={statuts.includes(cle)}
								onchange={(e) => (statuts = e.currentTarget.checked ? [...statuts, cle] : statuts.filter((x) => x !== cle))}
							/>
							{libelle}
						</label>
					{/each}
					{#if statuts.length}<button type="button" class="lien" onclick={() => (statuts = [])}>Tous</button>{/if}
				</div>
			{/if}
		</div>
	</div>
	</div>
	</div>
</section>

<!-- En-tête visible seulement à l'impression (PDF joint à la facture) -->
<header class="impression">
	<p class="emetteur">{espaceActif()?.nom}</p>
	<h1>Relevé de temps</h1>
	<p>{titreClient}{projetId ? ` · #${nomProjet(projetId)}` : ''}</p>
	<p>Du {new Date(`${du}T00:00:00`).toLocaleDateString('fr-FR')} au {new Date(`${au}T00:00:00`).toLocaleDateString('fr-FR')}</p>
</header>

{#if erreur}<p class="message erreur" role="alert">{erreur}</p>{/if}
{#if info}<p class="message succes no-print" role="status">{info}</p>{/if}

<section class="synthese" aria-label="Synthèse">
	<div class="bloc">
		<p class="titre">Heures</p>
		<dl>
			<div><dt>Réalisé</dt><dd>{hm(totalMinutes)} <span class="decimal">{decimales(totalMinutes)} h</span></dd></div>
			{#if totalMinutes > totalFacturable}<div class="seulement-impression ligne-offert"><dt>Offert</dt><dd>{hm(totalMinutes - totalFacturable)} <span class="decimal">{decimales(totalMinutes - totalFacturable)} h</span></dd></div>{/if}
			<div class="no-print"><dt>Facturable</dt><dd>{#if remise}<span class="remise no-print">-{remise.toLocaleString('fr-FR', { maximumFractionDigits: 2 })} %</span>{/if}{hm(totalFacturable)} <span class="decimal">{decimales(totalFacturable)} h</span></dd></div>
			<div class="no-print"><dt>Déjà facturé</dt><dd>{hm(totalFacture)} <span class="decimal">{decimales(totalFacture)} h</span></dd></div>
			<div class="no-print fort"><dt>Reste à facturer</dt><dd>{hm(totalResteAFacturer)} <span class="decimal">{decimales(totalResteAFacturer)} h</span></dd></div>
		</dl>
	</div>
	<div class="bloc no-print">
		<p class="titre">Montants</p>
		<dl>
			<div><dt>Facturable</dt><dd>{euros(montantFacturable)}</dd></div>
			<div><dt>Déjà facturé</dt><dd>{euros(montantFacture)}</dd></div>
			<div class="detail-ligne"><dt>dont payé</dt><dd>{euros(montantPaye)}</dd></div>
			<div class="fort"><dt>Reste à facturer</dt><dd>{euros(montantAFacturer)}</dd></div>
		</dl>
	</div>
</section>

{#if parClient.length > 0}
	<div class="defile" class:no-print={!avecHeuresParClient && !avecEtiquettesClient}>
	<table class="par-client">
		<caption>Par client</caption>
		<thead>
			<tr>
				<th scope="col">Client</th>
				{#if parClient.length > 1 || (!clientId && !entrepriseId)}<th scope="col">Heures</th>{/if}
				{#if avecDeplacements}<th scope="col" class="no-print">Déplacements</th>{/if}
				{#if avecEtiquettesClient}<th scope="col">Étiquettes</th>{/if}
				{#if avecTaux}<th scope="col" class="no-print">Montant estimé</th>{/if}
			</tr>
		</thead>
		<tbody>
			{#each parClient as l (l.cle)}
				<tr>
					<td>{l.nom}</td>
					{#if parClient.length > 1 || (!clientId && !entrepriseId)}<td class="nombre">{hm(l.minutes)} <span class="decimal">{decimales(l.minutes)} h</span></td>{/if}
					{#if avecDeplacements}
						<td class="nombre no-print">
							{#if l.deplacements}{l.deplacements} × {l.distance.toLocaleString('fr-FR')} km = {(l.deplacements * l.distance).toLocaleString('fr-FR')} km{/if}
						</td>
					{/if}
					{#if avecEtiquettesClient}<td>{listeEtiquettes(l.etiquettes)}</td>{/if}
					{#if avecTaux}<td class="nombre no-print">{l.taux ? `${((l.facturables / 60) * l.taux).toLocaleString('fr-FR', { style: 'currency', currency: 'EUR' })}` : '–'}</td>{/if}
				</tr>
			{/each}
		</tbody>
	</table>
	</div>
{/if}

{#if selection.size > 0}
	<div class="actions-masse no-print" role="group" aria-label="Changer le statut des temps cochés">
		<p class="compte">{selection.size} temps coché{selection.size > 1 ? 's' : ''} · {hm(minutesSelection)}</p>
		<div class="menu-statut">
			<button type="button" class="bouton secondaire petit" aria-expanded={menuStatut} onclick={() => (menuStatut = !menuStatut)}>
				Changer le statut ▾
			</button>
			{#if menuStatut}
				<div class="voile" role="presentation" onclick={() => (menuStatut = false)}></div>
				<div class="liste-statut" role="menu">
					{#each GROUPES as g, i (g.nom)}
						{#if i > 0}<hr />{/if}
						<button type="button" role="menuitem" onclick={() => choisir(g.oui)}>{g.oui.titre}</button>
						<button type="button" role="menuitem" onclick={() => choisir(g.non)}>{g.non.titre}</button>
					{/each}
				</div>
			{/if}
		</div>
	</div>
{/if}

{#if chargement}
	<Chargement />
{:else if temps.length === 0}
	<p class="doux">Aucun temps pour ces filtres.</p>
{:else}
	<div class="defile">
	<table class="detail">
		<caption>Détail des temps</caption>
		<thead>
			<tr>
				<th scope="col" class="no-print"><input type="checkbox" checked={toutCoche} onchange={basculerTout} aria-label="Tout cocher" /></th>
				<th scope="col">Date</th>
				<th scope="col">Horaires</th>
				{#if libellesVaries}<th scope="col">Client</th>{/if}
				{#if avecProjet}<th scope="col">Projet</th>{/if}
				{#if avecDescription}<th scope="col">Description</th>{/if}
				<th scope="col">Durée</th>
				<th scope="col" class="no-print">Statut</th>
				{#if avecOffert}<th scope="col" class="seulement-impression"><span class="visuellement-cache">Offert</span></th>{/if}
				<th scope="col" class="no-print"><span class="visuellement-cache">Modifier</span></th>
			</tr>
		</thead>
		<tbody>
			{#each temps as t (t.id)}
				<tr class:hors-rapport={selection.size > 0 && !selection.has(t.id)}>
					<td class="no-print"><input type="checkbox" checked={selection.has(t.id)} onchange={() => basculer(t.id)} aria-label="Cocher ce temps" /></td>
					<td>{jour(t.debut)}</td>
					<td class="nombre">{heure(t.debut)}–{heure(t.fin)}</td>
					{#if libellesVaries}<td>{nomAffiche(t)}</td>{/if}
					{#if avecProjet}<td>{nomProjet(t.projet_id) ? `#${nomProjet(t.projet_id)}` : ''}</td>{/if}
					{#if avecDescription}
						<td>
							{t.note ?? ''}
							{#if etiquettesDe(t).length}<span class="etiq">{etiquettesDe(t).map((e) => e.nom).join(', ')}</span>{/if}
						</td>
					{/if}
					<td class="nombre">{hms(duree(t))}</td>
					<td class="no-print"><StatutTemps {t} onchange={(champs) => changerStatut(t, champs)} /></td>
					{#if avecOffert}<td class="seulement-impression offert">{t.facturable ? '' : 'Offert'}</td>{/if}
					<td class="no-print">
						<button
							type="button"
							class="stylo"
							aria-label="Modifier ce temps"
							title="Modifier"
							onclick={() => (edition = { temps: t, etiquettes: (t.temps_etiquettes ?? []).map((x) => x.etiquette_id) })}
						>
							<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M4 20h4L19 9l-4-4L4 16v4zM14 6l4 4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" /></svg>
						</button>
					</td>
				</tr>
			{/each}
		</tbody>
		<tfoot>
			<tr>
				<td class="no-print"></td>
				<th scope="row" colspan={2 + (libellesVaries ? 1 : 0) + (avecProjet ? 1 : 0) + (avecDescription ? 1 : 0)}>Total réalisé</th>
				<td class="nombre">{hm(totalMinutes)} <span class="decimal">{decimales(totalMinutes)} h</span></td>
				<td class="no-print"></td>
				{#if avecOffert}<td class="seulement-impression"></td>{/if}
				<td class="no-print"></td>
			</tr>
		</tfoot>
	</table>
	</div>
{/if}

<p class="mention-editeur">
	Application <img src="/marque/logo-horizontal.png" alt="Agrafe" /> créée et éditée par Gertrude & Josefa
</p>

{#if edition && espaces.actifId}
	<TempsFormulaire
		espaceId={espaces.actifId}
		temps={edition.temps}
		etiquettesDuTemps={edition.etiquettes}
		fermer={(change) => {
			edition = null;
			if (change) charger();
		}}
	/>
{/if}

{#if confirmation}
	<div class="fond" role="presentation">
		<div class="fenetre" role="alertdialog" aria-modal="true" aria-labelledby="titre-conf">
			<h2 id="titre-conf">Marquer {selection.size} temps comme {confirmation.libelle} ?</h2>
			<p>Soit {hm(minutesSelection)} au total.</p>
			<div class="boutons">
				<button class="bouton secondaire" onclick={() => (confirmation = null)}>Annuler</button>
				<button class="bouton" onclick={appliquer}>Confirmer</button>
			</div>
		</div>
	</div>
{/if}

<style>
	.entete {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 1rem;
		flex-wrap: wrap;
	}
	h1 {
		margin: 0;
	}
	.exports {
		display: flex;
		gap: 0.5rem;
	}
	.filtres {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 1rem;
		margin: 1rem 0;
	}
	.ligne-periode {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		justify-content: space-between;
		gap: 0.75rem;
	}
	.deplier {
		font: inherit;
		font-weight: 600;
		display: inline-flex;
		align-items: center;
		gap: 0.4rem;
		padding: 0.5rem 0.9rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.deplier[aria-expanded='true'] {
		border-color: var(--petrole);
	}
	.compte {
		display: inline-grid;
		place-items: center;
		min-width: 1.4rem;
		height: 1.4rem;
		padding: 0 0.35rem;
		border-radius: 999px;
		background: var(--citron);
		color: var(--petrole);
		font-size: 0.8rem;
	}
	.periode {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		justify-content: space-between;
		gap: 0.75rem 1.5rem;
		padding: 1rem 0;
		margin-top: 1rem;
		border-top: 1px solid var(--bord);
		border-bottom: 1px solid var(--bord);
	}
	.pastilles {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
	}
	.pastilles button {
		font: inherit;
		font-size: 0.95rem;
		padding: 0.4rem 0.9rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--texte-doux);
		cursor: pointer;
	}
	.pastilles button:hover {
		border-color: var(--petrole);
		color: var(--petrole);
	}
	.pastilles .reinitialiser {
		border-style: dashed;
	}
	.pastilles button[aria-pressed='true'] {
		background: var(--citron);
		border-color: var(--citron);
		color: var(--petrole);
		font-weight: 600;
	}
	.fleche {
		font: inherit;
		font-size: 1.1rem;
		line-height: 1;
		width: 2.4rem;
		height: 2.4rem;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.fleche:hover {
		border-color: var(--petrole);
	}
	.dates {
		display: flex;
		align-items: center;
		gap: 0.5rem;
		min-width: 0;
	}
	.fleche {
		font: inherit;
		font-size: 1.1rem;
		line-height: 1;
		width: 2.4rem;
		height: 2.4rem;
		flex: none;
		border-radius: 999px;
		border: 1px solid var(--bord);
		background: var(--carte);
		color: var(--petrole);
		cursor: pointer;
	}
	.fleche:hover {
		border-color: var(--petrole);
	}
	/* Tableaux larges : ils défilent dans leur cadre sur petit écran, la page reste à sa largeur */
	.defile {
		position: relative;
		overflow-x: auto;
		-webkit-overflow-scrolling: touch;
		max-width: 100%;
	}
	@media print {
		.defile {
			overflow: visible;
		}
	}
	.dates label {
		margin: 0;
		font-weight: 500;
		color: var(--texte-doux);
	}
	.dates input {
		width: auto;
		min-width: 0;
		padding: 0.45rem 0.6rem;
	}
	@media (max-width: 560px) {
		/* Sur téléphone : flèche, deux dates, flèche, sur une ligne qui tient dans l'écran */
		.dates {
			width: 100%;
			display: grid;
			grid-template-columns: auto minmax(0, 1fr) minmax(0, 1fr) auto;
			gap: 0.4rem;
		}
		.dates label {
			position: absolute;
			width: 1px;
			height: 1px;
			overflow: hidden;
			clip: rect(0 0 0 0);
			white-space: nowrap;
		}
		.dates input {
			-webkit-appearance: none;
			appearance: none;
			width: 100%;
			min-width: 0;
			padding-left: 0.3rem;
			padding-right: 0.3rem;
			text-align: center;
		}
		.dates input::-webkit-date-and-time-value {
			text-align: center;
		}
	}
	.criteres {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(170px, 1fr));
		gap: 0 1rem;
	}
	@media (max-width: 760px) {
		.criteres {
			grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
		}
	}
	/* Un nom long ne doit pas élargir la case : il est coupé à la largeur du champ */
	.criteres > div {
		min-width: 0;
	}
	.criteres :global(select),
	.criteres :global(input),
	.criteres :global(button) {
		max-width: 100%;
		min-width: 0;
	}
	.synthese {
		display: grid;
		grid-template-columns: repeat(2, minmax(0, 1fr));
		gap: 1rem;
		margin-bottom: 1rem;
	}
	.synthese dl {
		margin: 0.4rem 0 0;
	}
	.synthese dl > div {
		display: flex;
		justify-content: space-between;
		align-items: baseline;
		gap: 1rem;
		padding: 0.3rem 0;
		border-top: 1px solid var(--bord);
	}
	.synthese dl > div:first-child {
		border-top: none;
	}
	.synthese dt {
		color: var(--texte-doux);
	}
	.synthese dd {
		margin: 0;
		font-weight: 600;
		font-variant-numeric: tabular-nums;
		white-space: nowrap;
	}
	.synthese .detail-ligne {
		border-top: none;
		padding-top: 0;
		font-size: 0.85rem;
	}
	.synthese .detail-ligne dt {
		padding-left: 0.75rem;
	}
	.synthese .detail-ligne dd {
		font-weight: 400;
		color: var(--texte-doux);
	}
	.synthese .fort dt {
		color: var(--encre);
		font-weight: 600;
	}
	.synthese .fort dd {
		font-family: var(--police-titre);
		font-size: 1.25rem;
	}
	.synthese > .bloc {
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		padding: 0.75rem 1rem;
	}
	.titre {
		margin: 0;
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	table {
		width: 100%;
		border-collapse: collapse;
		background: var(--carte);
		margin-bottom: 1rem;
	}
	caption {
		text-align: left;
		font-weight: 700;
		padding: 0.5rem 0;
	}
	th,
	td {
		text-align: left;
		padding: 0.5rem 0.6rem;
		border-bottom: 1px solid var(--bord);
		vertical-align: top;
	}
	thead th {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	.nombre {
		font-variant-numeric: tabular-nums;
		white-space: nowrap;
	}
	td input {
		width: auto;
	}
	.etiq {
		display: block;
		font-size: 0.85rem;
		color: var(--texte-doux);
		font-style: italic;
	}
	@media print {
		.etiq {
			color: #8a9496;
		}
	}
	tfoot th,
	tfoot td {
		font-weight: 700;
		border-bottom: 0;
	}
	.actions-masse {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		justify-content: space-between;
		gap: 0.6rem 1.5rem;
		padding: 0.75rem 1rem;
		background: var(--accent-clair);
		border-radius: var(--rayon);
		margin-bottom: 0.75rem;
	}
	.compte {
		margin: 0;
		font-weight: 600;
	}
	.multi {
		position: relative;
	}
	.multi-bouton {
		width: 100%;
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 0.5rem;
		font: inherit;
		text-align: left;
		padding: 0.65rem 0.9rem;
		border: 1px solid var(--bord);
		border-radius: var(--rayon-champ);
		background: var(--carte);
		color: var(--encre);
		cursor: pointer;
	}
	.multi-liste {
		position: absolute;
		z-index: 30;
		right: 0;
		top: calc(100% + 0.25rem);
		min-width: 100%;
		display: flex;
		flex-direction: column;
		gap: 0.2rem;
		padding: 0.5rem;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: var(--ombre);
	}
	.multi-choix {
		display: flex;
		align-items: center;
		gap: 0.55rem;
		padding: 0.4rem 0.5rem;
		font-weight: 400;
		white-space: nowrap;
		margin: 0;
		cursor: pointer;
	}
	.multi-choix input {
		width: 1.1rem;
		height: 1.1rem;
	}
	.menu-statut {
		position: relative;
	}
	.voile {
		position: fixed;
		inset: 0;
		z-index: 9;
	}
	.liste-statut {
		position: absolute;
		right: 0;
		top: calc(100% + 0.3rem);
		z-index: 10;
		display: flex;
		flex-direction: column;
		min-width: 12rem;
		padding: 0.3rem;
		background: var(--carte);
		border: 1px solid var(--bord);
		border-radius: var(--rayon);
		box-shadow: 0 6px 20px rgb(3 45 50 / 0.15);
	}
	.liste-statut button {
		font: inherit;
		text-align: left;
		background: none;
		border: 0;
		padding: 0.5rem 0.75rem;
		border-radius: var(--rayon-champ);
		color: var(--texte);
		cursor: pointer;
	}
	.liste-statut button:hover {
		background: var(--accent-clair);
	}
	.liste-statut hr {
		width: 100%;
		border: 0;
		border-top: 1px solid var(--bord);
		margin: 0.25rem 0;
	}
	.petit {
		padding: 0.35rem 0.7rem;
		font-size: 0.9rem;
	}
	.mention,
	.doux {
		font-size: 0.85rem;
		color: var(--texte-doux);
	}
	.impression {
		display: none;
	}
	.mention-editeur {
		display: none;
	}
	tr.hors-rapport td {
		opacity: 0.45;
	}
	tr.hors-rapport td:first-child {
		opacity: 1;
	}
	@media print {
		tr.hors-rapport {
			display: none;
		}
	}
	.remise {
		margin-right: 0.6rem;
		font-size: 0.8em;
		font-weight: 600;
		color: var(--erreur);
	}
	.offert {
		font-style: italic;
	}
	.decimal {
		font-size: 0.75em;
		font-weight: 400;
		color: var(--texte-doux);
		margin-left: 0.35rem;
	}
	.seulement-impression {
		display: none;
	}
	@media print {
		.seulement-impression {
			display: table-cell;
		}
		.synthese dl > div.ligne-offert {
			display: flex;
		}
	}
	.stylo {
		display: grid;
		place-items: center;
		width: 2rem;
		height: 2rem;
		border-radius: 50%;
		border: 0;
		background: none;
		color: var(--texte-doux);
		cursor: pointer;
	}
	.stylo:hover {
		background: var(--accent-clair);
		color: var(--petrole);
	}
	@media print {
		/* En bas de chaque page */
		/* le total ne se répète pas en bas de chaque page */
		tfoot {
			display: table-row-group;
		}
		.mention-editeur {
			display: block;
			position: fixed;
			left: 0;
			right: 0;
			bottom: 0;
			margin: 0;
			font-size: 0.65rem;
			color: var(--texte-doux);
			text-align: center;
		}
		.synthese {
			grid-template-columns: repeat(2, 1fr);
		}
		.mention-editeur img {
			height: 0.85rem;
			width: auto;
			vertical-align: -0.2rem;
			margin: 0 0.1rem;
		}
	}
	.fond {
		position: fixed;
		inset: 0;
		background: rgb(0 0 0 / 0.4);
		display: grid;
		place-items: center;
		padding: 1rem;
		z-index: 20;
	}
	.fenetre {
		background: var(--carte);
		border-radius: var(--rayon);
		padding: 1.5rem;
		max-width: 440px;
	}
	.fenetre h2 {
		margin: 0 0 0.5rem;
		font-size: 1.15rem;
	}
	.boutons {
		display: flex;
		justify-content: flex-end;
		gap: 0.5rem;
		margin-top: 1rem;
	}
	@media (max-width: 640px) {
		.detail {
			font-size: 0.85rem;
		}
		.synthese {
			grid-template-columns: 1fr;
			gap: 0.5rem;
		}
	}
	@media print {
		/* Impression plus compacte : tout le relevé suit la taille de base */
		:global(html) {
			font-size: 11px;
		}
		.no-print {
			display: none !important;
		}
		.impression {
			display: block;
			margin-bottom: 1rem;
		}
		.impression h1 {
			font-size: 1.4rem;
			margin: 0.25rem 0;
		}
		.impression p {
			margin: 0.1rem 0;
		}
		.emetteur {
			font-weight: 700;
		}
		.synthese > .bloc,
		table {
			border-color: #999;
		}
		tr {
			break-inside: avoid;
		}
	}
</style>
