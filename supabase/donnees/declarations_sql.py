"""Génère les insertions SQL du référentiel des déclarations à partir de declarations_roussillon.xlsx.
Usage : python3 declarations_sql.py declarations_roussillon.xlsx pack > sortie.sql"""
import sys, collections
from openpyxl import load_workbook

CODES = {
    'Identification (habilitation)': 'identification',
    "Modification de l'identification": 'modification_identification',
    'Affectation parcellaire': 'affectation_parcellaire',
    'Renonciation à produire': 'renonciation_produire',
    'Revendication': 'revendication',
    'Transaction vrac ou retiraison': 'transaction_vrac',
    'Transaction vrac export': 'transaction_vrac',
    'Conditionnement': 'conditionnement',
    'Intention de conditionnement': 'conditionnement',
    'Déclaration avant mise en bouteille': 'conditionnement',
    'Expédition vrac hors de France': 'expedition',
    'Repli': 'repli',
    'Déclassement': 'declassement',
    'Taille': 'taille',
    'Intention de plantation muscat': 'plantation',
    'Renoncement à la dénomination géographique': 'renonciation',
    'Changement de dénomination': 'changement_denomination',
    "Changement de dénomination vers l'IGP": 'changement_denomination',
    'Aménagement de parcelle': 'amenagement_parcelle',
    'Mise en élevage sous bois': 'elevage_bois',
    'Aptitude rancio': 'aptitude_rancio',
    'Contrôle interne pré-mise': 'controle_pre_mise',
    'Intention de récolte de raisins surmûris': 'intention_surmuris',
    'Déclaration de mutage': 'mutage',
}


def origine(source):
    s = source or ''
    if s.startswith('CDC'):
        return 'Cahier des charges'
    if s.startswith('Formul') or s.startswith('Modèle de DI'):
        return 'Formulaire'
    if s.startswith('Plan'):
        return 'Plan de contrôle'
    return 'Dispositions INAO'


def q(v):
    if v is None or v == '':
        return 'null'
    if isinstance(v, (int, float)):
        return str(int(v))
    return "'" + str(v).replace("'", "''") + "'"


def decalage(annee):
    if annee and str(annee).startswith('N+'):
        return int(str(annee)[2:])
    return 0


wb = load_workbook(sys.argv[1], read_only=True)
pack = sys.argv[2]
ws = wb['Déclarations']
rows = list(ws.iter_rows(min_row=2, values_only=True))
vus = collections.Counter()
lignes = []
for (siqo, app, portee, intitule, dest, type_, jour, mois, annee, delai, unite, evt, period, oblig, cond, source) in rows:
    code = CODES.get(intitule, 'autre')
    org = origine(source)
    base = f'{pack}|{siqo}|{app}|{portee}|{intitule}|{org}'
    vus[base] += 1
    cle = f'{base}|{vus[base]}'
    lignes.append('(' + ', '.join(q(v) for v in (
        cle, pack, siqo, app, code, intitule, portee or 'Toutes', dest, type_, jour, mois, decalage(annee),
        None if annee in (None, 'N') or str(annee).startswith('N+') else annee,
        delai, unite, evt, period, oblig, cond, org, source)) + ')')

print('insert into public.referentiel_declarations')
print('  (cle, pack, siqo, appellation, declaration, intitule, portee, destinataire, type_echeance, echeance_jour, echeance_mois, decalage_annee,')
print('   annee_libelle, delai, unite, evenement, periodicite, obligatoire, conditions, origine, source)')
print('values')
print(',\n'.join(lignes))
print("""on conflict (cle) do update set
  siqo = excluded.siqo, appellation = excluded.appellation, declaration = excluded.declaration, intitule = excluded.intitule,
  portee = excluded.portee, destinataire = excluded.destinataire, type_echeance = excluded.type_echeance,
  echeance_jour = excluded.echeance_jour, echeance_mois = excluded.echeance_mois, decalage_annee = excluded.decalage_annee,
  annee_libelle = excluded.annee_libelle, delai = excluded.delai, unite = excluded.unite, evenement = excluded.evenement,
  periodicite = excluded.periodicite, obligatoire = excluded.obligatoire, conditions = excluded.conditions,
  origine = excluded.origine, source = excluded.source, mis_a_jour = now();""")
print(f'-- {len(lignes)} lignes', file=sys.stderr)
