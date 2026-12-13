"""Déclarations, dates et registres du pack 66, tirés des cahiers des charges et plans de contrôle.
Année : N = année de récolte (millésime). Usage : python3 declarations_roussillon.py sortie.xlsx"""
import sys
from openpyxl import Workbook
from openpyxl.styles import Font, Alignment, PatternFill

CR, CRV, MAU, RIV, GR, MDR, CC = ('Côtes du Roussillon', 'Côtes du Roussillon Villages', 'Maury', 'Rivesaltes',
                                  'Grand Roussillon', 'Muscat de Rivesaltes', 'Côtes Catalanes')
COL, BGC, CV, BAN = 'Collioure', 'Banyuls grand cru', 'Côte Vermeille', 'Banyuls'
LRO = 'Formulaires LRO ENR GEN 06'
PDO = "Pays d'Oc"
SRC = {CR: 'CDC Côtes du Roussillon (arrêté du 22/03/2022), chap. II', CRV: 'CDC Côtes du Roussillon Villages (BO du 11/12/2025), chap. II',
       MAU: 'CDC Maury (23/11/2011), chap. II', RIV: 'CDC Rivesaltes (arrêté du 14/06/2023), chap. II',
       GR: 'CDC Grand Roussillon (décret du 01/12/2011), chap. II', MDR: 'CDC Muscat de Rivesaltes (arrêté du 22/10/2026), chap. II',
       CC: 'CDC IGP Côtes Catalanes (arrêté du 14/05/2020), chap. 2', COL: 'CDC Collioure (décret du 07/12/2011), chap. II',
       BGC: 'CDC Banyuls grand cru (décret du 07/12/2011), chap. II', CV: 'CDC IGP Côte Vermeille (arrêté du 28/11/2011), chap. 2', BAN: 'CDC Banyuls (arrêté du 04/07/2024), chap. II', PDO: "CDC IGP Pays d'Oc (arrêté du 31/03/2025), chap. 2", 'AOP': 'INAO-DEC-CONT-8 v08-05 (01/10/2026), B.1'}
SIQO = {CC: 'IGP', CV: 'IGP', PDO: 'IGP'}

D = []  # déclarations


def d(app, decl, dest, type_, jour=None, mois=None, annee=None, delai=None, unite=None, evt=None, period=None,
      portee='Toutes', oblig='Oui', cond='', art=''):
    D.append([SIQO.get(app, 'AOP'), app, portee, decl, dest, type_, jour, mois, annee, delai, unite, evt, period, oblig, cond,
              (SRC.get(app, app) + (', ' + art if art else ''))])


ODG, OC, ODG_OC = 'ODG', 'OC', 'ODG et OC'
DPAP = 'Affectation parcellaire'
RENON = 'Renonciation à produire'
REV = 'Revendication'
VRAC = 'Transaction vrac ou retiraison'
COND = 'Conditionnement'
EXP = 'Expédition vrac hors de France'
REPLI = 'Repli'
DECL = 'Déclassement'
TAILLE = 'Taille'
PLANT = 'Intention de plantation muscat'

# Identification, commune aux AOP
DI = 'Modèle de DI AOC Languedoc-Roussillon (INAO, 20/08/2026) et notice'
for app in (CR, CRV, MAU, RIV, GR, MDR, COL, BGC, BAN):
    d(app, 'Identification (habilitation)', ODG, 'Date fixe', 15, 7, 'N', portee='Dépôt initial, production de raisins ou vinification',
      cond="Une déclaration par SIRET, qui peut couvrir plusieurs AOC, déposée auprès de l'ODG de son choix. Joindre la fiche CVI (et l'affectation parcellaire le cas échéant). Vaut demande d'habilitation : décision sous 6 mois (certification) ou 4 mois (inspection).")
    D[-1][-1] = DI
    d(app, 'Identification (habilitation)', ODG, "Avant l'événement", delai=2, unite='mois', evt="le démarrage de l'activité", portee='Dépôt initial, autres activités (élevage, négoce vrac, conditionnement)')
    D[-1][-1] = DI
    d(app, "Modification de l'identification", ODG, 'Sans délai', evt="toute modification de l'opérateur ou de ses outils de production",
      cond="L'ODG la transmet à l'organisme de contrôle. Modalités à voir avec l'ODG ou l'OC.")
    D[-1][-1] = DI + ' ; INAO-DEC-CONT-8 B.1.1.1'

# Côtes du Roussillon
d(CR, DPAP, ODG, 'Date fixe', 1, 5, 'N', cond="Liste des parcelles. Reconduite d'office si rien ne change. Contenu : EVV ou SIRET, cave coopérative, et par parcelle référence cadastrale, surface, année de plantation, cépage, densité, écartements, manquants > 20 %, dispositions transitoires.", art='I.1')
d(CR, DPAP, ODG, 'Date fixe', 31, 3, 'N', portee='Nouvel opérateur ou modification majeure', art='I.1')
d(CR, RENON, ODG, 'Date fixe', 15, 8, 'N', oblig='Si renonciation', cond="Ou jusqu'au début des vendanges en cas d'accident climatique. Préciser pour chaque parcelle si elle va vers une AOC plus générale. Une renonciation CRV, Grand Roussillon, Maury ou Rivesaltes vaut affectation en Côtes du Roussillon.", art='I.1 b et I.2')
d(CR, REV, ODG, 'Date fixe', 31, 5, 'N+1', cond="Et au moins 5 jours ouvrés avant la première transaction, retiraison ou le premier conditionnement. Indique couleur, mention primeur, volume, EVV ou SIRET, lieu d'entrepôt. Joindre la déclaration de récolte et, selon le cas, la déclaration de production ou un extrait de comptabilité matières.", art='I.3')
d(CR, VRAC, OC, 'Encadré', delai=5, unite='jours ouvrés', evt='après la transaction, et au moins 5 jours ouvrés avant la première retiraison', cond="Retiraison plus rapide : prévenir l'OC, qui donne son accord avant l'enlèvement.", art='I.4')
d(CR, COND, OC, 'Périodique', 10, None, None, period='Mensuelle, avant le 10 du mois suivant', cond='Récapitulatif des lots conditionnés.', art='I.5')
d(CR, COND, OC, 'Périodique', 10, None, None, period='Trimestrielle, avant le 10 du trimestre suivant', portee='Plus de 12 conditionnements par an', art='I.5')
d(CR, EXP, OC, "Avant l'événement", delai=10, unite='jours ouvrés', evt="l'expédition", cond='Préciser les volumes.', art='I.6')
d(CR, REPLI, "ODG de l'appellation, ODG et OC de l'appellation plus générale", "Avant l'événement", delai=8, unite='jours ouvrés', evt='le repli', art='I.7')
d(CR, DECL, ODG_OC, "Après l'événement", delai=7, unite='jours ouvrés', evt='le déclassement', cond='Au plus tard.', art='I.8')
d(CR, TAILLE, ODG, 'Date fixe', 1, 4, 'N', portee='Cordon de Royat rajeuni à plus de 10 %', cond='Liste des parcelles concernées.', art='I.9')

# Côtes du Roussillon Villages
d(CRV, DPAP, ODG, 'Date fixe', 1, 5, 'N', cond="Comme Côtes du Roussillon, en précisant la dénomination géographique complémentaire et l'équipement d'irrigation.", art='I.1')
d(CRV, DPAP, ODG, 'Date fixe', 31, 3, 'N', portee='Nouvel opérateur ou modification majeure', art='I.1')
d(CRV, RENON, ODG, 'Date fixe', 15, 8, 'N', oblig='Si renonciation', cond="Vaut aussi pour une dénomination géographique complémentaire. Ou jusqu'au début des vendanges en cas d'accident climatique.", art='I.2')
d(CRV, REV, ODG, 'Date fixe', 31, 5, 'N+1', cond='Et au moins 5 jours ouvrés avant la première transaction ou retiraison. Mêmes pièces que Côtes du Roussillon.', art='I.3')
d(CRV, REV, ODG, 'Date fixe', 15, 11, 'N+1', portee='Les Aspres', art='I.3')
d(CRV, VRAC, OC, 'Encadré', delai=5, unite='jours', evt='après la transaction, et au moins 5 jours ouvrés avant la première retiraison', cond="Retiraison plus rapide : accord de l'OC avant l'enlèvement.", art='I.4')
d(CRV, COND, OC, 'Périodique', 10, period='Mensuelle, avant le 10 du mois suivant', art='I.5')
d(CRV, COND, OC, 'Périodique', 10, period='Trimestrielle, avant le 10 du trimestre suivant', portee='Plus de 12 conditionnements par an', art='I.5')
d(CRV, EXP, OC, "Avant l'événement", delai=10, unite='jours ouvrés', evt="l'expédition", art='I.6')
d(CRV, REPLI, "ODG de l'appellation, ODG et OC de l'appellation plus générale", "Avant l'événement", delai=8, unite='jours ouvrés', evt='le repli', art='I.7')
d(CRV, 'Renoncement à la dénomination géographique', ODG_OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le renoncement', portee='Vin avec dénomination géographique vendu en CRV', art='I.8')
d(CRV, DECL, ODG_OC, "Après l'événement", delai=7, unite='jours ouvrés', evt='le déclassement', art='I.9')
d(CRV, TAILLE, ODG, 'Date fixe', 1, 4, 'N', portee='Cordon de Royat rajeuni à plus de 10 % des ceps', art='I.10')

# Maury
d(MAU, DPAP, ODG, 'Date fixe', 1, 5, 'N', cond="Reconduite d'office. Distingue les parcelles pour vins tranquilles. Joindre la liste des parcelles à plus de 20 % de manquants.", art='I.1')
d(MAU, RENON, ODG, 'Date fixe', 15, 8, 'N', oblig='Facultative', cond="Ou jusqu'au début des vendanges en cas d'accident climatique.", art='I.2')
d(MAU, REV, ODG, 'Date fixe', 1, 2, 'N+1', cond="Avant cette date. Vins doux naturels : joindre déclaration de récolte, déclaration définitive de mutage, déclaration de production le cas échéant. Rouges tranquilles : déclaration de récolte et déclaration de production ou comptabilité matières.", art='I.3')
d(MAU, VRAC, ODG_OC, 'Encadré', delai=10, unite='jours', evt='avant la retiraison, à partir de la signature de la transaction', cond='Lot fractionné retiré à plus d\'un mois d\'écart : une déclaration par retiraison.', art='I.4')
d(MAU, COND, OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le conditionnement du lot', art='I.5')
d(MAU, COND, OC, 'Périodique', period='Trimestrielle (pas de date limite dans le cahier des charges)', portee='Plus de 12 conditionnements par an', art='I.5')
d(MAU, COND, ODG_OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le début du conditionnement', portee='Mentions blanc et grenat', cond='Complétée des informations de revendication, elle vaut déclaration de revendication.', art='I.6')
d(MAU, EXP, OC, "Avant l'événement", delai=10, unite='jours ouvrés', evt="l'expédition", art='I.7')
d(MAU, REPLI, ODG_OC, "Avant l'événement", delai=15, unite='jours ouvrés', evt='le repli', portee='Vins doux naturels', art='I.8')
d(MAU, DECL, ODG_OC, "Après l'événement", delai=7, unite='jours ouvrés', evt='le déclassement', art='I.9')
d(MAU, PLANT, ODG, 'Date fixe', 15, 11, 'Année avant plantation', portee='Muscat à petits grains B et muscat d\'Alexandrie B', cond='Par parcelle : référence cadastrale, surface, cépage prévu.', art='I.10')

# Rivesaltes
d(RIV, DPAP, ODG, 'Date fixe', 1, 5, 'N', cond="Reconduite d'office. Une renonciation Maury vaut affectation en Rivesaltes.", art='I.1')
d(RIV, DPAP, ODG, 'Date fixe', 31, 3, 'N', portee='Nouvel opérateur ou modification majeure', art='I.1')
d(RIV, RENON, ODG, 'Date fixe', 15, 8, 'N', oblig='Si renonciation', cond="Ou jusqu'au début des vendanges en cas d'accident climatique.", art='I.2')
cond_riv = "Au plus tard, et au moins 5 jours ouvrés avant la première transaction, retiraison ou le premier conditionnement. Joindre déclaration de récolte, déclaration définitive de mutage, déclaration de production le cas échéant."
d(RIV, REV, ODG, 'Date fixe', 30, 10, 'N+2', portee='Ambré et tuilé', cond=cond_riv, art='I.3 a')
d(RIV, REV, ODG, 'Date fixe', 15, 6, 'N+2', portee='Grenat', cond=cond_riv, art='I.3 b')
d(RIV, REV, ODG, 'Date fixe', 15, 12, 'N+1', portee='Rosé', cond=cond_riv, art='I.3 c')
d(RIV, VRAC, OC, 'Encadré', delai=5, unite='jours ouvrés', evt='après la transaction, et au moins 5 jours ouvrés avant la première retiraison', art='I.4')
d(RIV, COND, OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le conditionnement du lot', cond='Au choix avec la déclaration mensuelle.', art='I.5')
d(RIV, COND, OC, 'Périodique', 10, period='Mensuelle, au plus tard le 10 du mois suivant', cond='Au choix avec la déclaration par lot.', art='I.5')
d(RIV, COND, OC, 'Périodique', 10, period='Trimestrielle, au plus tard le 10 du trimestre suivant', portee='Plus de 12 conditionnements par an', oblig='Au choix', art='I.5')
d(RIV, DECL, ODG_OC, "Après l'événement", delai=7, unite='jours ouvrés', evt='le déclassement', art='I.6')

# Grand Roussillon
d(GR, DPAP, ODG, 'Date fixe', 1, 5, 'N', cond="Reconduite d'office. Joindre la liste des parcelles à plus de 20 % de manquants. Une renonciation Maury, Muscat de Rivesaltes, Rivesaltes ou Banyuls vaut affectation en Grand Roussillon.", art='I.1')
d(GR, RENON, ODG, 'Date fixe', 15, 8, 'N', oblig='Facultative', cond="Ou jusqu'au début des vendanges en cas d'accident climatique.", art='I.2')
d(GR, REV, ODG, 'Date fixe', 30, 4, 'N+3', cond='Au plus tard. Joindre déclaration de récolte, déclaration définitive de mutage, déclaration de production le cas échéant.', art='I.3')
d(GR, VRAC, OC, 'Encadré', delai=5, unite='jours', evt='après la transaction, et au moins 5 jours ouvrés avant la première retiraison', art='I.4')
d(GR, COND, OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le premier conditionnement du lot', cond="Déclaration d'intention de conditionnement.", art='I.5')
d(GR, EXP, OC, "Avant l'événement", delai=10, unite='jours ouvrés', evt="l'expédition", art='I.6')
d(GR, DECL, ODG_OC, "Après l'événement", delai=7, unite='jours ouvrés', evt='le déclassement', art='I.7')
d(GR, TAILLE, ODG, "Avant l'événement", evt='la fin de la 2e année après la plantation', portee='Parcelles destinées au cordon de Royat', art='I.8')
d(GR, TAILLE, ODG, 'Date fixe', 1, 11, 'Année avant la taille', portee='Gobelet transformé en cordon de Royat', art='I.8')
d(GR, PLANT, ODG, 'Date fixe', 15, 11, 'Année avant plantation', portee="Muscat à petits grains B et muscat d'Alexandrie B", art='I.9')

# Muscat de Rivesaltes
d(MDR, DPAP, ODG, 'Date fixe', 1, 5, 'N', cond="Reconduite d'office. SIRET, ou EVV à défaut. Irrigation à préciser.", art='I.1')
d(MDR, RENON, ODG, 'Date fixe', 15, 8, 'N', oblig='Facultative', cond="Ou jusqu'au début des vendanges en cas d'accident climatique.", art='I.1')
d(MDR, REV, ODG, 'Date fixe', 15, 4, 'N+1', cond='Avant cette date. Joindre déclaration de récolte, déclaration définitive de mutage, déclaration de production le cas échéant.', art='I.2')
d(MDR, VRAC, OC, 'Encadré', delai=5, unite='jours', evt='après la transaction, et au moins 5 jours ouvrés avant la première retiraison', art='I.3')
d(MDR, COND, 'OC (non vinificateur) ou ODG (vinificateur)', 'Périodique', 10, period='Mensuelle, avant le 10 du mois suivant', art='I.4')
d(MDR, COND, 'OC (non vinificateur) ou ODG (vinificateur)', 'Périodique', 10, period='Trimestrielle, avant le 10 du trimestre suivant', portee='Plus de 12 conditionnements par an', oblig='Au choix', art='I.4')
d(MDR, COND, ODG, "Après l'événement", delai=1, unite='jour', evt='le conditionnement du lot', portee='Muscat de Noël', cond='Vaut revendication si un seul conditionnement couvre tout le Muscat de Noël.', art='I.5')
d(MDR, DECL, ODG, "Après l'événement", delai=7, unite='jours ouvrés', evt='le déclassement', cond="L'ODG la transmet à l'OC.", art='I.6')

# Collioure et Banyuls grand cru
for app in (COL, BGC, BAN):
    d(app, DPAP, ODG, 'Date fixe', 1, 2, 'N', cond="Reconduite d'office. Par parcelle, la part de chaque cépage si elle est complantée. Joindre la liste des parcelles avec manquants." + (" Le texte Collioure dit « 1er février de l'année qui précède la récolte » pour le dépôt initial : à vérifier." if app == COL else ''), art='I.1')
    d(app, RENON, ODG, 'Date fixe', 15, 8, 'N', oblig='Facultative', cond="Ou jusqu'au début des vendanges en cas d'accident climatique." + (" Une renonciation Banyuls, Banyuls grand cru ou Grand Roussillon vaut affectation en Collioure." if app == COL else ''), art='I.2' if app == COL else 'I.1')
    d(app, REV, ODG, 'Date fixe', 1, 2, 'N+1', portee='Ambré et traditionnel' if app == BAN else 'Toutes', cond="Avant cette date. Joindre la déclaration de récolte" + (", la déclaration définitive de mutage" if app in (BGC, BAN) else '') + ", et le cas échéant la déclaration de production ou un extrait de comptabilité matières." + (" Indiquer la mention." if app in (BGC, BAN) else ''), art='I.3' if app == COL else 'I.2')
    a = 3 if app == BAN else 4
    d(app, VRAC, ODG_OC, 'Encadré', delai=10, unite='jours', evt='avant la retiraison, à partir de la signature de la transaction', cond="Lot fractionné retiré à plus d'un mois d'écart : une déclaration par retiraison.", art='I.%d' % a)
    d(app, COND, ODG_OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le conditionnement du lot', art='I.%d' % (a + 1))
    d(app, COND, ODG_OC, 'Périodique', period='Trimestrielle (pas de date limite dans le cahier des charges)', portee='Plus de 12 conditionnements par an, étalés sur au moins 6 mois', art='I.%d' % (a + 1))
    n = {COL: 6, BGC: 6, BAN: 7}[app]
    d(app, EXP, OC, "Avant l'événement", delai=10, unite='jours ouvrés', evt="l'expédition", cond='Préciser les volumes.', art='I.%d' % n)
    d(app, REPLI, ODG_OC, "Après l'événement", delai=15, unite='jours ouvrés' if app == COL else 'jours', evt='le repli', cond='Au plus tard. Préciser les volumes.', art='I.%d' % (n + 1))
    d(app, DECL, ODG_OC, "Après l'événement", delai=7, unite='jours ouvrés', evt='le déclassement', cond='Préciser les volumes.', art='I.%d' % (n + 2))
    d(app, 'Aménagement de parcelle', ODG, "Avant l'événement", delai=4, unite='semaines', evt='le début des travaux', portee='Travaux au-delà du défonçage classique', cond="Topographie, sous-sol, couche arable, murets ou terrasses. L'ODG transmet à l'INAO.", art='I.%d' % (n + 3))
d(BAN, REV, ODG, 'Date fixe', 15, 6, 'N+2', portee='Blanc et rimage', cond="Au plus tard. Mêmes pièces. La déclaration de conditionnement complétée vaut revendication.", art='I.2')
d(BAN, REV, ODG, 'Date fixe', 1, 7, 'N+1', portee='Rosé', cond='Au plus tard. Mêmes pièces.', art='I.2')
d(BAN, COND, ODG_OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le début du conditionnement', portee='Blanc et rimage', cond='Complétée des informations de revendication, elle vaut revendication.', art='I.5')
d(BAN, "Intention de conditionnement", ODG_OC, "Avant l'événement", delai=8, unite='jours ouvrés', evt='le début du conditionnement', portee='Rosé, conditionné ou fait conditionner', art='I.6')
for app in (COL, BAN):
    d(app, 'Contrôle interne pré-mise', ODG, "Avant l'événement", delai=7, unite='jours ouvrés', evt="la séance d'examen organoleptique", oblig='Si choisi', cond="Si l'opérateur fait contrôler le lot avant la mise (15 jours avant au plus tôt), il prévient l'ODG.")
    D[-1][-1] = 'Plan de contrôle LRO ' + app + ', 3.1'

# Pratique LRO (formulaires)
for app in (BAN, BGC, COL, CV):
    d(app, COND, 'LRO', 'Encadré', delai=8, unite='jours ouvrés', evt="avant l'opération, et au plus tard 10 jours ouvrés après", cond="Formulaire de mise sous conditionnement. Petit vrac (tireuse) : 8 jours avant le début de la mise à la consommation. Plus large que le cahier des charges (8 jours ouvrés avant).")
    D[-1][-1] = LRO + ' 107 indice D'
    if app == CV:
        d(app, VRAC, 'LRO', "Avant l'événement", delai=5, unite='jours ouvrés', evt='la retiraison en France', cond="Déclaration du vendeur. Pour la première sortie de propriété, le contrat enregistré par l'interprofession vaut déclaration.")
    else:
        d(app, VRAC, 'LRO', 'Encadré', delai=5, unite='jours ouvrés', evt='après la signature du contrat, et au plus tard 10 jours ouvrés avant la retiraison', cond="Déclaration du vendeur, avec le nom de l'acheteur. Pour la première sortie de propriété, le contrat enregistré par l'interprofession vaut déclaration. Plus strict que le cahier des charges.")
    D[-1][-1] = LRO + ' 108 indice B'
d(CR, REPLI, "ODG de l'appellation, ODG de l'appellation plus générale et LRO", "Avant l'événement", delai=7, unite='jours ouvrés', evt='le repli', portee='Repli en AOC Languedoc', cond="Délai du cahier des charges, jamais moins de 7 jours ouvrés. Joindre la revendication (vinificateur) ou la comptabilité matières ou la transaction vrac (non vinificateur).")
D[-1][-1] = LRO + ' 109 indice B'
D.append(D[-1][:]); D[-1][1] = CRV

# IGP Côte Vermeille
d(BGC, 'Mise en élevage sous bois', OC, "Après l'événement", delai=15, unite='jours', evt='la mise sous bois', cond='Au plus tard.', art='I.3')

d(CV, 'Aptitude rancio', ODG, 'Date fixe', 31, 8, 'N+3', portee='Mention rancio', cond="Au plus tard. Destinataire non précisé dans le texte (ODG par analogie avec Côtes Catalanes).", art='1')
d(CV, 'Intention de conditionnement', ODG, "Avant l'événement", evt='tout conditionnement', portee='Mention rancio', cond='Destinataire non précisé dans le texte.', art='1')

# IGP Côtes Catalanes
pi = 'Plan d\'inspection IGP Côtes Catalanes (30/09/2024)'
d(CC, 'Identification (habilitation)', ODG, "Avant l'événement", delai=2, unite='mois', evt='toute mise en œuvre du cahier des charges', cond="Modèle INAO du 23/09/2024, au Syndicat de défense de l'IGP Côtes Catalanes, avec accusé de réception. Joindre la fiche CVI (cave particulière) ou l'encépagement global de la cave coopérative.")
D[-1][-1] = pi + ', 2.1'
d(CC, "Modification de l'identification", ODG, 'Sans délai', evt="changement d'identité, d'outil de production ou d'adresse du lieu de vinification", cond="Habilitation caduque après 3 années consécutives sans activité.")
D[-1][-1] = pi + ', 2.2'
d(CC, REV, ODG, 'Délai non précisé', portee='Vinificateurs', cond="Totale ou partielle. Aucune date dans le cahier des charges ni le plan d'inspection : à confirmer auprès de l'ODG.")
D[-1][-1] = pi + ', 1.2 et 4.4.2'
d(CC, "Aptitude rancio", ODG, 'Date fixe', 31, 8, 'N+3', portee='Mention rancio', cond='Au plus tard.', art='A')
d(CC, "Intention de conditionnement", ODG, "Avant l'événement", evt='tout conditionnement', portee='Mention rancio', art='A')
d(CC, "Intention de conditionnement", ODG, "Avant l'événement", evt="le premier conditionnement de l'année civile", period='Annuelle', portee='Conditionneurs non vinificateurs')
D[-1][-1] = pi + ', 4.4.2'
for x in (COND, 'Transaction vrac export', 'Changement de dénomination', DECL):
    d(CC, x, 'ODG et OI (Qualisud)', 'Délai non précisé', portee='Non vinificateurs' if x in (COND, 'Transaction vrac export') else 'Toutes',
      cond="Citée dans le plan d'inspection sans délai : à confirmer auprès de l'ODG." + (" Lot conservé 10 jours en attente d'un éventuel prélèvement." if x == 'Transaction vrac export' else ''))
    D[-1][-1] = pi + ', 1.2 et 4.4.2'

# IGP Pays d'Oc
d(PDO, REV, ODG, 'Délai non précisé', cond="Mention du millésime obligatoire. La première revendication est accompagnée de l'imprimé récapitulatif des surfaces Pays d'Oc en production ; chaque demande, d'une fiche d'identité du vin. Négociants vinificateurs : liste des fournisseurs de vendange.")
d(PDO, REV, ODG, 'Date fixe', 1, 2, 'N+1', portee='Sur lie', cond="Revendication possible à partir de cette date (pas avant).")
d(PDO, "Intention de récolte de raisins surmûris", ODG, 'Sans délai', evt='la récolte', portee='Raisins surmûris', cond='Au moment de la récolte. Les surmûris figurent à part dans la déclaration de récolte et la revendication.')
d(PDO, "Déclaration avant mise en bouteille", ODG_OC, "Avant l'événement", evt='toute mise en bouteille', portee='Sur lie', cond='Mise en bouteille possible à partir du 21 mars N+1.')
d(PDO, 'Changement de dénomination vers l\'IGP', ODG, 'Date fixe', 31, 12, 'N+1', cond='Au plus tard.')

# Formulaires de revendication de l'ODG (Maison des Vignerons)
F_CR = "Formulaire DREV Côtes du Roussillon et Villages (ODG, v14/10/2026)"
F_CC = "Formulaire DREV IGP Côtes Catalanes (ODG, v21/09/2026)"
F_RG = "Formulaire DREV Rivesaltes grenat (ODG, v30/01/2026)"
F_RA = "Formulaire DREV Rivesaltes ambré tuilé (ODG, v28/08/2026)"
for app in (CR, CRV):
    d(app, REV, ODG, 'Date fixe', 31, 5, 'N+1', cond="Et au moins 5 jours ouvrés avant la transaction, la retiraison ou le premier conditionnement. Enregistrée seulement si l'affectation parcellaire a été envoyée. Cotisation 1,84 €/hl HT (dont 0,54 € pour l'organisme d'inspection) et droit INAO 0,17 €/hl.")
    D[-1][-1] = F_CR
d(CC, REV, ODG, 'Date fixe', 31, 12, 'N+1', cond="Joindre le bulletin d'analyse COFRAC avec attestation de conformité, le n° de cuve identique à celui du bulletin. L'ODG a 10 jours ouvrés après réception pour signifier un contrôle produit. Cotisation 1,09 €/hl HT (dont 0,09 € pour l'organisme d'inspection) et droit INAO 0,04 €/hl.")
D[-1][-1] = F_CC
d(RIV, REV, ODG, 'Date fixe', 15, 6, 'N+2', portee='Grenat', cond="Et au moins 5 jours ouvrés avant la transaction, la retiraison ou le premier conditionnement. Intensité colorante supérieure à 4. Enregistrée seulement avec l'affectation parcellaire et le règlement. Cotisation 2,71 €/hl HT (dont 0,61 € pour l'organisme d'inspection) et droit INAO 0,15 €/hl.")
D[-1][-1] = F_RG
d(RIV, REV, ODG, 'Date fixe', 30, 10, 'N+2', portee='Ambré et tuilé', cond="Et au moins 5 jours ouvrés avant la transaction, la retiraison ou le premier conditionnement. Intensité colorante : ambré 2,50 au plus, tuilé 2,80 au moins. Revendication plus d'un mois avant la fin de l'élevage : copie du contrat d'achat (volume et date de mise en marché). Cotisation 2,71 €/hl HT (dont 0,61 €) et droit INAO 0,15 €/hl.")
D[-1][-1] = F_RA
d(RIV, COND, ODG, "Avant l'événement", delai=8, unite='jours ouvrés', evt='chaque conditionnement', portee='Grenat', cond="Sur la plateforme de l'ODG : la revendication ne vaut plus déclaration de conditionnement. Conditionnement en bouteille de verre avant le 30 juin N+2.")
D[-1][-1] = F_RG
d(RIV, 'Déclaration de mutage', ODG, 'Délai non précisé', cond="Saisie en ligne sur le site de l'ODG (Maison des Vignerons). Mutage avant le 31 décembre N.")
D[-1][-1] = F_RA

# Dates et conditions par produit
P = []


def p(app, portee, elevage='', marche='', circulation='', cond_lim='', contenant='', autre='', art=''):
    P.append([SIQO.get(app, 'AOP'), app, portee, elevage, marche, circulation, cond_lim, contenant, autre, SRC.get(app, app).replace(', chap. II', '').replace(', chap. 2', '') + (', ' + art if art else '')])


D645 = 'Article D.645-17 du code rural'
p(CR, 'Primeur ou nouveau', marche=D645, circulation='1er novembre N', art='IX.4')
p(CR, 'Blancs et rosés', marche=D645, circulation='15 novembre N', art='IX.4')
p(CR, 'Rouges', marche=D645, circulation='1er décembre N', art='IX.4')
p(CR, 'Tous lots conditionnés', autre="Analyse 15 jours avant à 15 jours après le conditionnement, bulletin conservé 6 mois.", art='IX.2')
p(CRV, 'Sans dénomination, Latour-de-France', elevage='31 janvier N+1', marche='15 février N+1', circulation='15 décembre N', art='IX.2 et IX.5')
p(CRV, 'Caramany, Lesquerde', elevage='31 janvier N+1', marche='15 février N+1', circulation='15 décembre N', autre='Carignan vinifié en macération carbonique.', art='IX.2 et IX.5')
p(CRV, 'Les Aspres, Tautavel', elevage='15 septembre N+1', marche='1er octobre N+1', circulation='15 décembre N', art='IX.2 et IX.5')
p(CRV, 'Tous lots conditionnés', autre="Analyse 15 jours avant à 15 jours après le conditionnement, bulletin conservé 6 mois.", art='IX.3')
p(MAU, 'Blanc et grenat', elevage='1er mai N+1, milieu réducteur, dont 3 mois en bouteille', marche='1er mai N+1', cond_lim='30 juin N+2', contenant='Bouteille de verre, par le récoltant vinificateur ou sa cave coopérative', art='IX.2 à IX.5')
p(MAU, 'Ambré et tuilé', elevage='1er mars N+3, milieu oxydatif', marche='1er mars N+3', circulation='15 février N+3', contenant='Bouteille de verre ou contenant hermétique sous vide de 5 L maximum', art='IX.2 à IX.5')
p(MAU, "Hors d'âge", elevage='1er septembre N+5', marche='1er septembre N+5', circulation='15 août N+5', contenant='Bouteille de verre ou contenant hermétique sous vide de 5 L maximum', art='IX.2 à IX.5')
p(MAU, 'Rancio', elevage="Jusqu'au goût de rancio", contenant='Bouteille de verre ou contenant hermétique sous vide de 5 L maximum', art='IX.2')
p(MAU, 'Rouges tranquilles', elevage='1er mars N+1', marche='1er mars N+1', circulation='15 février N+1', art='IX.2 et IX.5')
p(MAU, 'Tous lots conditionnés', autre="Analyse 15 jours avant à 15 jours après le conditionnement, bulletin conservé 6 mois.", art='IX.3')
p(RIV, 'Tous', autre="Mutage avant le 31 décembre N. Compléments de mutage possibles jusqu'à la revendication (10 % d'alcool pur au total). Analyse 15 jours avant à 15 jours après le conditionnement, bulletin conservé 6 mois.", art='IX.1 et IX.3')
p(RIV, 'Grenat', elevage='30 avril N+1, milieu réducteur', marche='1er mai N+1', cond_lim='30 juin N+2', contenant='Bouteille de verre', art='IX.2 à IX.5')
p(RIV, 'Ambré et tuilé', elevage='31 août N+2, milieu oxydatif', marche='1er septembre N+2', contenant='Bouteille de verre ou contenant hermétique sous vide de 5 L maximum', art='IX.2 à IX.5')
p(RIV, "Hors d'âge", elevage='31 août N+5', marche='1er septembre N+5', contenant='Bouteille de verre ou contenant hermétique sous vide de 5 L maximum', art='IX.2 à IX.5')
p(RIV, 'Rosé', marche=D645, cond_lim='31 décembre N+1', contenant='Bouteille de verre', art='IX.3 et IX.5')
p(RIV, 'Rancio', elevage="Jusqu'au goût de rancio", contenant='Bouteille de verre ou contenant hermétique sous vide de 5 L maximum', art='IX.2')
p(GR, 'Tous', elevage='1er septembre N+3', marche='1er septembre N+3', circulation='15 août N+3', contenant='Bouteille de verre ou contenant hermétique sous vide de 5 L maximum', autre="Mutage avant le 31 décembre N, compléments jusqu'à la revendication. Analyse 15 jours avant à 15 jours après le conditionnement, bulletin conservé 6 mois.", art='IX.1 à IX.5')
p(MDR, 'Muscat de Rivesaltes', elevage='15 février N+1', marche='15 février N+1', contenant='Bouteille ou contenant hermétique sous vide de 5 L maximum', autre="Mutage avant le 31 décembre N. Analyse 15 jours avant à 15 jours après le conditionnement, bulletin conservé 6 mois.", art='IX.1 à IX.5')
p(MDR, 'Muscat de Noël', marche=D645, cond_lim='1er décembre N', contenant='Conditionné par le récoltant vinificateur ou sa cave coopérative', art='IX.3 et IX.5')
p(COL, 'Rouges', elevage='15 mai N+1', marche='1er juin N+1', circulation='15 mai N+1', autre='Macération de 5 jours au moins.', art='IX.2 et IX.5')
p(COL, 'Blancs', elevage='15 février N+1', marche='1er mars N+1', circulation='15 février N+1', art='IX.2 et IX.5')
p(COL, 'Rosés', marche=D645, circulation='1er décembre N', art='IX.5')
p(COL, 'Tous lots conditionnés', autre="Analyse avant la mise, ou au plus tard 15 jours après, bulletin conservé 6 mois. Bouteilles stockées dans un lieu spécifique, isolé et tempéré.", art='IX.3 et IX.4')
p(BGC, 'Tous', elevage='1er juin N+3, en bois, chez le vinificateur', marche='1er juin N+3', circulation='15 mai N+3', autre="Mutage avant le 31 décembre N, compléments jusqu'à la revendication. Analyse avant la mise, ou au plus tard 15 jours après, bulletin conservé 6 mois.", art='IX.1 à IX.5')
p(BGC, "Hors d'âge", elevage='1er septembre N+5', marche='1er septembre N+5', circulation='15 août N+5', art='IX.2 et IX.5')
p(BGC, 'Rancio', elevage="Jusqu'au goût de rancio", art='IX.2')
p(BAN, 'Tous', autre="Mutage avant le 31 décembre N, compléments jusqu'à la revendication. Analyse avant la mise, ou au plus tard 15 jours après, bulletin conservé 6 mois. Pas de date de circulation dans le cahier des charges.", art='IX')
p(BAN, 'Blanc et rimage', elevage='1er mai N+1, milieu réducteur', marche='1er mai N+1', cond_lim='30 juin N+2', art='IX.2 à IX.5')
p(BAN, 'Ambré et traditionnel', elevage='1er septembre N+2, milieu oxydatif', marche='1er septembre N+2', art='IX.2 et IX.5')
p(BAN, "Hors d'âge", elevage='1er septembre N+5', marche='1er septembre N+5', art='IX.2 et IX.5')
p(BAN, 'Rosé', marche=D645, cond_lim='31 décembre N+1', contenant='Bouteille', art='IX.3 et IX.5')
p(BAN, 'Rancio', elevage="Jusqu'au goût de rancio", art='IX.2')
p(CV, 'Élevage oxydatif (hors rancio)', elevage='1er mars N+1', marche='1er mars N+1', art='8 et 9')
p(CV, 'Rancio', elevage='31 août N+5, milieu oxydatif', marche='1er septembre N+5', autre="Raisins à 238 g/l de sucre au moins. Contenant unique : soutirage d'un cinquième au plus par an après 5 ans. Contenant de plusieurs récoltes : vente d'un cinquième du volume, 6 mois après le dernier ajout.", art='6, 8 et 9')
p(PDO, 'Raisins surmûris', elevage='6 mois minimum après la récolte', autre='100 % du millésime revendiqué.', art='8.1')
p(PDO, 'Sur lie', elevage='Un seul hiver en cuve ou en fût', cond_lim='Mise en bouteille à partir du 21 mars N+1', contenant='Dans la zone géographique ou la zone de proximité immédiate', art='8.1.2 et 8.2')
p(CC, 'Élevage oxydatif (hors rancio)', elevage='1er mars N+1', marche='1er mars N+1', art='8 et 9')
p(CC, 'Rancio', elevage='31 août N+5, milieu oxydatif', marche='1er septembre N+5', autre="Contenant unique : soutirage d'un cinquième au plus par an après 5 ans. Contenant de plusieurs récoltes : vente d'un cinquième du volume, 6 mois après le dernier ajout.", art='8 et 9')
p(CC, 'Tous', autre="Analyse en autocontrôle dans le mois qui précède la revendication ou la mise en marché. Au conditionnement : 1 mois avant à 15 jours après.")
P[-1][-1] = pi + ', 4.4.1'

# Registres et documents
R = [
    ['AOP', 'Toutes', 'Registre de suivi de maturité', 'Par unité culturale, ou à la vendange, ou par contenant (au mutage pour les VDN). Collioure et Banyuls grand cru : sucre par unité culturale et TAV naturel par contenant.', 'Cahiers des charges, chap. II.II'],
    ['AOP', 'Toutes', 'Plan de cave', 'Nombre, désignation et contenance des récipients.', 'Cahiers des charges, chap. II.II'],
    ['AOP', 'Maury, Grand Roussillon, Muscat de Rivesaltes, Collioure, Banyuls grand cru', 'Registre des dispositions transitoires', 'Parcelles sous dispositions transitoires (encépagement, conduite).', 'Cahiers des charges, chap. II.II'],
    ['AOP', 'Toutes', 'Registre des manipulations', 'À tenir à disposition pour chaque lot conditionné.', 'Cahiers des charges, IX.3 ; D.645-18 du code rural'],
    ['AOP', 'Toutes', 'Échantillons des lots conditionnés', '4 bouteilles (ou 1 bag in box de 3 L, 2 L en Côtes du Roussillon et Villages) par lot, gardés 6 mois.', 'Plans de contrôle Qualisud, 4.3.2'],
    ['AOP', 'Toutes', 'Documents d\'autocontrôle', 'Conservés 5 ans minimum.', 'INAO-DEC-CONT-8, A.2'],
    ['AOP', 'VDN', 'Déclaration de mutage et de complément de mutage', 'Jointe à la revendication (déclaration définitive).', 'Plans de contrôle Qualisud, VS3'],
    ['AOP', 'Toutes', 'Autres documents cités', "Fiche CVI, déclarations de récolte et de production, registre de cave, registre d'entrées et sorties, DRM, DAE, factures, bulletins d'analyse, registre de conditionnement, carnet de pressoir.", 'INAO-DEC-CONT-8, A.2'],
    ['AOP', 'Banyuls, Collioure', 'Échantillons des lots conditionnés (LRO)', "Vinificateur : 6 bouteilles ou 2 BIB. Éleveur non vinificateur : 4 bouteilles ou 2 BIB. Simple conditionneur : 4 bouteilles ou 1 BIB. Gardés 6 mois après la mise, et jusqu'à 6 mois après la fin de l'élevage.", 'Plans de contrôle LRO, 3.2'],
    ['AOP', 'Banyuls grand cru', 'Échantillons des lots conditionnés (LRO)', '4 bouteilles de 50 cl ou équivalent, ou 1 BIB, gardés 6 mois.', 'Plan de contrôle LRO Banyuls grand cru'],
    ['Tous', 'Banyuls, Banyuls grand cru, Collioure, Côte Vermeille', "Engagement envers LRO", "Mêmes engagements que Qualisud, plus : prévenir l'ODG sans délai de tout changement (raison sociale, statut, sites, outils, organisation). Marque LRO et COFRAC interdites sans accord écrit.", 'LRO DOC CERT 03 02 indice B'],
    ['AOP', 'Rivesaltes', 'Échantillons des lots conditionnés (formulaire ODG)', "4 bouteilles de 50 cl ou équivalent, ou un contenant sous vide de 2 L, par lot, gardés 6 mois ; registre des manipulations ; analyse 15 jours avant à 15 jours après la mise.", F_RG],
    ['IGP', 'Côtes Catalanes', 'Échantillons des lots conditionnés', '4 bouteilles de 75 cl (ou 1 bag in box de 2 L) par lot, gardés 3 mois ou jusqu\'à la mise suivante.', pi + ', 4.4.2'],
    ['IGP', 'Côtes Catalanes', 'Documents d\'autocontrôle', "Conservés 2 ans plus l'année en cours. Rancio : jusqu'à la première année de commercialisation.", pi + ', 4.2.1'],
    ['IGP', 'Côtes Catalanes', 'Registre de cave (soutirages)', 'Vins élevés en milieu oxydatif et rancios.', pi + ', II'],
    ['Tous', 'Toutes', 'Registre des réclamations clients', "Toute réclamation sur la conformité au cahier des charges, avec analyse, action et clôture. À montrer à l'organisme certificateur sur demande.", 'Qualisud CERT01/6-1, engagement j'],
]

# Points à vérifier
V = [
    ['Maury', "Le cahier des charges date de 2011. Recherche INAO et BO agri du 13/12/2026 : aucune version plus récente trouvée. Retenu tel quel."],
    ['Rivesaltes', "Le plan de contrôle cite une déclaration de repli (Rivesaltes, Muscat de Noël), absente du cahier des charges de 2023. Délai à trouver."],
    ['Rivesaltes', "Pas de date de circulation entre entrepositaires, ni de déclaration d'expédition hors de France dans le cahier des charges."],
    ['Côtes Catalanes', "Revendication : 31 décembre N+1 d'après le formulaire de l'ODG. Conditionnement, vrac export, changement de dénomination, déclassement : sans délai écrit, à demander à l'ODG."],
    ['Maury, Grand Roussillon', "Délai de la récapitulative trimestrielle non précisé."],
    ['Côtes du Roussillon', "Vrac : « au plus 5 jours ouvrés après la transaction » ; CRV, Grand Roussillon et Muscat disent 5 jours (pas ouvrés)."],
    ['Pack 66', "Documents absents : plans de contrôle IGP Pays d'Oc et Côte Vermeille. Vins sans IG : pas de cahier des charges, seulement les obligations nationales. Grand Roussillon déborde sur l'Aude (Fitou, Leucate…)."],
    ['Banyuls, Banyuls grand cru, Collioure, Côte Vermeille', "Les formulaires LRO donnent des délais différents du cahier des charges : conditionnement de 8 jours ouvrés avant à 10 jours ouvrés après ; vrac dans les 5 jours ouvrés après le contrat et 10 jours ouvrés avant la retiraison. Lequel retenir pour les échéances ?"],
    ['Maury', "Le formulaire de repli VDN (LRO) s'adresse à LRO, alors que le plan de contrôle Maury 2026 est de Qualisud."],
    ['Syndicat de la Côte Vermeille', "Les formulaires LRO donnent encore cru.banyuls@orange.fr ; la notice DI 2026 et LRO donnent contact@lesvigneronssurmer.com (retenu)."],
    ['Maury', "Adresse de l'ODG : Maison des Vignerons (notice DI 2026, retenue), 94 avenue Jean Jaurès (formulaire LRO 110), 1 place de la Mairie à Maury (fiche INAO, tél. 04 68 59 00 95)."],
    ['Banyuls', "Mesures transitoires : traditionnel élevé jusqu'au 1er mai N+3, contre 1er septembre N+2 au chapitre IX."],
    ['Collioure', "Affectation parcellaire : « avant le 1er février de l'année qui précède la récolte », puis « avant le 1er février qui précède chaque récolte » pour les modifications. Retenu : 1er février N."],
    ['Collioure, Banyuls grand cru', "Repli déclaré après coup (15 jours ouvrés à Collioure, 15 jours en grand cru), alors qu'il se déclare avant dans les autres AOP."],
    ['Côte Vermeille', "Aptitude rancio et intention de conditionnement : destinataire non écrit."],
    ['Toutes', "Déclarations nationales (récolte, production, stock, DRM, mutage) citées sans date : elles relèvent des douanes, pas de ces documents."],
]

O = [
    ['ODG', 'Syndicat des vignobles de la Côte Vermeille', 'Banyuls, Banyuls grand cru, Collioure, IGP Côte Vermeille', 'Mas Reig, BP 75, 66650 Banyuls-sur-Mer', '06 70 86 16 77', 'contact@lesvigneronssurmer.com', 'lesvigneronssurmer.com', 'Notice DI 2026, site LRO'],
    ['ODG', 'Syndicat de défense des AOC Côtes du Roussillon et Côtes du Roussillon Villages', 'Côtes du Roussillon, Côtes du Roussillon Villages et dénominations', 'Maison des Vignerons, 19 avenue de Grande-Bretagne, BP 649, 66006 Perpignan Cedex', '06 88 38 98 21', 'mv@maisondesvignerons66.fr', 'maisondesvignerons66.fr', 'Notice DI 2026'],
    ['ODG', "Syndicat de défense de l'AOC Rivesaltes et Grand Roussillon", 'Rivesaltes, Grand Roussillon', 'Maison des Vignerons, 19 avenue de Grande-Bretagne, BP 649, 66006 Perpignan Cedex', '06 88 38 98 21', 'mv@maisondesvignerons66.fr', 'maisondesvignerons66.fr', 'Notice DI 2026'],
    ['ODG', "Syndicat de défense de l'AOC Muscat de Rivesaltes", 'Muscat de Rivesaltes', 'Maison des Vignerons, 19 avenue de Grande-Bretagne, BP 649, 66006 Perpignan Cedex', '06 88 38 98 21', 'mv@maisondesvignerons66.fr', 'maisondesvignerons66.fr', 'Notice DI 2026'],
    ['ODG', "Syndicat de défense de l'AOC Maury", 'Maury', 'Adresse administrative : Maison des Vignerons, 19 avenue de Grande-Bretagne, BP 649, 66006 Perpignan Cedex', '06 88 38 98 21', 'mv@maisondesvignerons66.fr', '', 'Notice DI 2026 (le formulaire LRO 110 donne 94 avenue Jean Jaurès, 66460 Maury, contact@maury-aop.fr)'],
    ['ODG', "Syndicat de défense de l'IGP Côtes Catalanes", 'IGP Côtes Catalanes', '19 avenue de Grande-Bretagne, BP 649, 66006 Perpignan Cedex', '', '', '', 'DI IGP Côtes Catalanes 2024'],
    ['OC', 'LRO Sud de France', 'Banyuls, Banyuls grand cru, Collioure, IGP Côte Vermeille', '6 avenue Maréchal Juin, BP 40340, 11103 Narbonne Cedex', '04 68 65 42 60', 'contact@lr-origine.com', 'lr-origine.com', 'Formulaires et plans de contrôle LRO'],
    ['OC', 'Qualisud', 'Côtes du Roussillon, Villages, Maury, Rivesaltes, Grand Roussillon, Muscat de Rivesaltes, IGP Côtes Catalanes', '', '', '', '', 'Plans de contrôle Qualisud'],
]
FORM = [
    [F_CR, 'Déclaration de revendication', 'Côtes du Roussillon, Côtes du Roussillon Villages', 'Syndicat des AOC Côtes du Roussillon et Villages', "CVI, exploitant ; par ligne : AOC, dénomination complémentaire, couleur, volume ; cotisation calculée"],
    [F_CC, 'Déclaration de revendication', 'IGP Côtes Catalanes', "Syndicat de l'IGP Côtes Catalanes", "CVI, exploitant, téléphone, logement du vin, laboratoire ; par cuve : n° de cuve, cépage étiqueté, couleur, volume (hl), destination (vrac, conditionnement, élevage rancio), date prévue ; pièce : bulletin d'analyse COFRAC"],
    [F_RG, 'Déclaration de revendication', 'Rivesaltes grenat', 'Syndicat des AOC Rivesaltes et Grand Roussillon', "CVI, exploitant ; volume (hl) ; cotisation calculée"],
    [F_RA, 'Déclaration de revendication', 'Rivesaltes ambré et tuilé', 'Syndicat des AOC Rivesaltes et Grand Roussillon', "CVI, exploitant ; volume ambré, volume tuilé (hl) ; cotisation calculée"],
    ['DI AOC Languedoc-Roussillon, modèle INAO du 20/08/2026', "Déclaration d'identification", 'Toutes les AOP du Roussillon (et du Languedoc)', "ODG au choix de l'opérateur", "SIRET, EVV, raison sociale, adresse, contacts ; activités par AOC (PR, V, E, F, C) et dénominations ; outil de production par activité (caves coopératives, métayage, irrigation, lieux de vinification, d'élevage, de conditionnement et de stockage, prestataires) ; engagements, contrôle interne pour les non-membres"],
    ['DI IGP Côtes Catalanes, modèle INAO du 23/09/2024', "Déclaration d'identification", 'IGP Côtes Catalanes', "Syndicat de défense de l'IGP Côtes Catalanes", "Raison sociale, SIRET, CVI, siège, responsable ; activités (producteur, vinificateur, éleveur, négociant, conditionneur) ; engagements ; pièces : fiche CVI ou encépagement de la cave coopérative"],
    ['ENR GEN 06 107 indice D', 'Déclaration de mise sous conditionnement', 'Banyuls, Banyuls grand cru, Collioure, IGP Côte Vermeille', 'LRO', 'Opérateur, EVV, SIRET, adresse, lieu d\'entrepôt, contact ; par lot : AOC ou IGP, couleur, mention, millésime, volume (hl), cuves ou fûts, type (bouteille, BIB, petit vrac), n° de lot, date'],
    ['ENR GEN 06 108 indice B', 'Déclaration préalable des transactions vrac, retiraisons ou expéditions hors de France', 'Banyuls, Banyuls grand cru, Collioure, IGP Côte Vermeille', 'LRO', 'Opérateur ; par lot : AOC ou IGP, couleur, mention, millésime, volume (hl), cuves, nom et adresse de l\'acheteur'],
    ['ENR GEN 06 109 indice B', 'Déclaration de repli en AOC Languedoc', 'Côtes du Roussillon, Villages, Collioure', 'ODG initial, ODG Languedoc, LRO', 'Opérateur ; AOC initiale, couleur, millésime, volume, cuves ; pièces : revendication ou comptabilité matières'],
    ['ENR GEN 06 110 indice A', 'Déclaration de repli vins doux naturels', 'Banyuls grand cru, Maury', 'ODG de l\'AOC repliée et LRO', 'Opérateur ; AOC repliée, AOC plus générale, couleur, mention, millésime, volume, cuves ou fûts'],
]

wb = Workbook()
fill = PatternFill('solid', fgColor='E8E3D8')


def feuille(ws, entetes, lignes, largeurs):
    ws.append(entetes)
    for l in lignes:
        ws.append(l)
    for c in ws[1]:
        c.font = Font(bold=True)
        c.fill = fill
    for i, w in enumerate(largeurs, 1):
        ws.column_dimensions[ws.cell(1, i).column_letter].width = w
    for row in ws.iter_rows():
        for c in row:
            c.alignment = Alignment(wrap_text=True, vertical='top')
    ws.freeze_panes = 'D2'
    ws.auto_filter.ref = ws.dimensions


ws = wb.active
ws.title = 'Déclarations'
feuille(ws, ['siqo', 'appellation', 'portée', 'déclaration', 'destinataire', "type d'échéance", 'jour', 'mois', 'année',
             'délai', 'unité', 'événement de référence', 'périodicité', 'obligatoire', 'conditions et précisions', 'source'],
        D, [6, 22, 24, 28, 22, 16, 6, 6, 12, 6, 12, 30, 26, 12, 60, 40])
feuille(wb.create_sheet('Dates produits'), ['siqo', 'appellation', 'portée', 'élevage minimum jusqu\'au', 'mise en marché consommateur à partir du',
                                           'circulation entre entrepositaires à partir du', 'conditionnement au plus tard', 'contenant',
                                           'autres conditions', 'source'], P, [6, 22, 26, 26, 24, 22, 16, 34, 50, 36])
feuille(wb.create_sheet('Registres'), ['siqo', 'appellations', 'registre ou document', 'contenu et durée', 'source'], R, [6, 28, 34, 70, 40])
feuille(wb.create_sheet('Organismes'), ['rôle', 'nom', 'appellations', 'adresse', 'téléphone', 'e-mail', 'site', 'source'], O, [6, 34, 44, 40, 14, 30, 24, 30])
feuille(wb.create_sheet('Formulaires'), ['référence', 'titre', 'appellations', 'destinataire', 'champs'], FORM, [22, 40, 36, 26, 80])
feuille(wb.create_sheet('À vérifier'), ['appellation', 'point'], V, [26, 110])
wb.save(sys.argv[1])
print(len(D), 'déclarations,', len(P), 'lignes produits,', len(R), 'registres,', len(V), 'points')
