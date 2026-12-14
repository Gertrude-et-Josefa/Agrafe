"""Classeur de vérification du référentiel : feuille 1 « BDD complète » sans codes douane ni interpro,
puis une feuille par vignoble (pack) avec tous les codes. Usage : python3 classeur_verification.py entree.xlsx sortie.xlsx"""
import sys
from openpyxl import load_workbook, Workbook
from openpyxl.styles import Font, PatternFill

FEUILLES = {'Roussillon': '66'}  # nom de la feuille → pack
CODES = ['nc8_moins_2l', 'nc8_2_10l', 'nc8_plus_10l', 'interpro_moins_2l', 'interpro_2_10l', 'interpro_plus_10l']

src = load_workbook(sys.argv[1], read_only=True).active
lignes = list(src.iter_rows(values_only=True))
entetes, donnees = list(lignes[0]), lignes[1:]
i_pack = entetes.index('pack')
garde = [i for i, h in enumerate(entetes) if h not in CODES]

wb = Workbook()
fond = PatternFill('solid', fgColor='E8E3D8')


def remplir(ws, cols, rows):
    ws.append([entetes[i] for i in cols])
    for r in rows:
        ws.append([r[i] for i in cols])
    for c in ws[1]:
        c.font = Font(bold=True)
        c.fill = fond
    ws.freeze_panes = 'B2'
    ws.auto_filter.ref = ws.dimensions
    larg = {'code_inao': 12, 'siqo': 6, 'appellation': 30, 'vignoble': 20, 'libelle': 48, 'couleur': 8, 'cepage': 24, 'type': 18, 'code_negociant': 16, 'pack': 6}
    for j, i in enumerate(cols, 1):
        ws.column_dimensions[ws.cell(1, j).column_letter].width = larg.get(entetes[i], 14)


ws = wb.active
ws.title = 'BDD complète'
remplir(ws, garde, donnees)
for nom, pack in FEUILLES.items():
    rows = [r for r in donnees if r[i_pack] and pack in str(r[i_pack]).split(', ')]
    remplir(wb.create_sheet(nom), list(range(len(entetes))), rows)
    print(nom, len(rows))
wb.save(sys.argv[2])
print('BDD complète', len(donnees))
