/**
 * Traduit les messages d'erreur de Supabase en français clair.
 * @param {unknown} erreur
 */
export function messageErreur(erreur) {
	const brut =
		erreur instanceof Error ? erreur.message : typeof erreur === 'object' && erreur && 'message' in erreur ? String(erreur.message) : String(erreur ?? '');
	if (erreur && typeof erreur === 'object' && /** @type {any} */ (erreur).lisible) return brut;
	const texte = brut.toLowerCase();
	if (/fichiers\.relation_id|"relation_id" of relation "fichiers"/.test(texte)) return "Pièces jointes des relations : la base n'est pas encore à jour (migration 54 à passer dans Supabase).";
	if (/parent_id/.test(texte)) return "Sites : la base n'est pas encore à jour (migration 45 à passer dans Supabase).";
	if (/charger_referentiel|apercu_referentiel|annuler_import_referentiel/.test(texte)) return "Référentiel : la base n'est pas encore à jour (migration 44 à passer dans Supabase).";
	if (/categorie_accise|appliquer_referentiel|referentiel_import/.test(texte)) return "Référentiel : la base n'est pas encore à jour (migration 43 à passer dans Supabase).";
	if (/destinataires|column "tva"|organismes\.tva/.test(texte)) return "Destinataires : la base n'est pas encore à jour (migration 42 à passer dans Supabase).";
	if (/agenda_evenement|agenda_calendrier|agenda_par/.test(texte)) return "Agenda : la base n'est pas encore à jour (migration 40 à passer dans Supabase).";
	if (/chose_note_id/.test(texte)) return "Notes des choses à faire : la base n'est pas encore à jour (migration 38 à passer dans Supabase).";
	if (/espaces_administration|definir_packs|public\.packs|relation "packs"/.test(texte))
		return "Packs : la base n'est pas encore à jour (migration 37 à passer dans Supabase).";
	if (/special_check|trames_declaration_check|intitule|type_echeance|annee_libelle/.test(texte))
		return "Déclarations : la base n'est pas encore à jour (migration 36 à passer dans Supabase).";
	if (/produit_id|contenance_cl|public\.produits|public\.trames/.test(texte))
		return "La base n'est pas encore à jour (migrations 31 à 34 à passer dans Supabase, dans l'ordre).";
	if (/millesimes|mois_exclus|special|assignation_speciale|generer_speciales/.test(texte))
		return "Déclarations : la base n'est pas encore à jour (migrations 31 à 34 à passer dans Supabase, dans l'ordre).";
	if (/public\.sites|site_id|acces_site_ou_lien/.test(texte))
		return "Sites : la base n'est pas encore à jour (migration 29 à passer dans Supabase).";
	if (/acces_clients/.test(texte))
		return "Liens : la base n'est pas encore à jour (migration 28 à passer dans Supabase).";
	if (/complement/.test(texte))
		return "Complément : la base n'est pas encore à jour (migration 27 à passer dans Supabase).";
	if (/clients.*role|role.*clients|'role' column/.test(texte))
		return "Rôle : la base n'est pas encore à jour (migration 26 à passer dans Supabase).";
	if (/a_cocher/.test(texte))
		return "Suivi : la base n'est pas encore à jour (migration 25 à passer dans Supabase).";
	if (/points_controle|controles_taches|verification/.test(texte))
		return "Vérification : la base n'est pas encore à jour (migration 24 à passer dans Supabase).";
	if (/public\.liens|'liens'|"liens"|relation "liens"/.test(texte))
		return "Liens : la base n'est pas encore à jour (migration 15 à passer dans Supabase).";
	if (/statut_id/.test(texte) && /choses_a_faire/.test(texte) && /column|colonne|schema cache/.test(texte))
		return "Choses à faire : la base n'est pas encore à jour (migration 23 à passer dans Supabase).";
	if (/fichiers\.chose_id|choses_a_faire\.note|column "note" of relation "choses_a_faire"|'note' column of 'choses_a_faire'/.test(texte))
		return "Choses à faire : la base n'est pas encore à jour (migration 21 à passer dans Supabase).";
	if (/chose_id/.test(texte))
		return "Chrono : la base n'est pas encore à jour (migration 20 à passer dans Supabase).";
	if (/referentiel_viticole|chercher_appellations|ajouter_appellation|est_administrateur|cuvees\.cepages|column "cepages"/.test(texte))
		return "Référentiel : la base n'est pas encore à jour (migration 19 à passer dans Supabase).";
	if (/fin_le|p_fin/.test(texte))
		return "Tâches : la base n'est pas encore à jour (migration 18 à passer dans Supabase).";
	if (/mois_annee/.test(texte))
		return "Tâches : la base n'est pas encore à jour (migration 17 à passer dans Supabase).";
	if (/jour_mois|replanifiee/.test(texte))
		return "Tâches : la base n'est pas encore à jour (migration 14 à passer dans Supabase).";
	if (/bases_|cuvees|dossiers|documents|cahiers_charges|importer_lignes/.test(texte))
		if (texte.includes('relation') || texte.includes('schema cache') || texte.includes('does not exist') || texte.includes('could not find'))
			return "La base n'est pas encore à jour (migration 13 à passer dans Supabase).";
	if (/suivi|membres_de|suivi_id/.test(texte))
		if (texte.includes('relation') || texte.includes('schema cache') || texte.includes('does not exist') || texte.includes('could not find'))
			return "Suivi : la base n'est pas encore à jour (migration 12 à passer dans Supabase).";
	if (/taches|choses_a_faire|statuts_taches|generer_taches|arreter_prestation|bucket not found/.test(texte))
		if (texte.includes('relation') || texte.includes('schema cache') || texte.includes('does not exist') || texte.includes('could not find') || texte.includes('not found'))
			return "Tâches : la base n'est pas encore à jour (migration 11 à passer dans Supabase).";
	if (texte.includes('paye_si_facture'))
		return "Payé sans être facturé : la base n'est pas encore à jour (migration 3 à passer dans Supabase).";
	if (texte.includes('entreprises_nom_unique')) return 'Cette entreprise existe déjà pour ce client.';
	if (texte.includes('entreprise'))
		if (texte.includes('relation') || texte.includes('schema cache') || texte.includes('does not exist') || texte.includes('could not find'))
			return "Entreprises : la base n'est pas encore à jour (migration 6 à passer dans Supabase).";
	if (/fiches_types|rubriques|champs|options_champs|valeurs_champs|contacts|organismes|installer_fiches/.test(texte))
		if (texte.includes('relation') || texte.includes('schema cache') || texte.includes('does not exist') || texte.includes('could not find'))
			return "Fiches : la base n'est pas encore à jour (migration 10 à passer dans Supabase).";
	if (texte.includes('archived_at'))
		return "Archives : la base n'est pas encore à jour (migration 4 à passer dans Supabase).";
	if (texte.includes('invalid login credentials')) return 'E-mail ou mot de passe incorrect.';
	if (texte.includes('email not confirmed'))
		return "Votre adresse n'est pas encore confirmée : cliquez sur le lien reçu par e-mail.";
	if (texte.includes('user already registered')) return 'Un compte existe déjà avec cette adresse.';
	if (texte.includes('password should be at least'))
		return 'Le mot de passe doit contenir au moins 8 caractères.';
	if (texte.includes('rate limit') || texte.includes('too many'))
		return 'Trop de tentatives. Patientez quelques minutes avant de réessayer.';
	if (texte.includes('dynamically imported module') || texte.includes('importing a module script failed') || texte.includes('module script'))
		return "Une nouvelle version d'Agrafe est en ligne : rechargez la page puis recommencez.";
	if (texte.includes('failed to fetch') || texte.includes('network'))
		return 'Connexion impossible. Vérifiez votre accès à internet.';
	return 'Une erreur est survenue. Réessayez, et si le problème persiste, contactez-nous.';
}
