"""Ajoute la colonne « pack » au référentiel viticole. Usage : python3 packs.py entree.xlsx sortie.xlsx"""
import sys, collections
from openpyxl import load_workbook

PACKS = {
    '66': {
        'AOP': {'Banyuls', 'Banyuls grand cru', 'Collioure', 'Côtes du Roussillon', 'Côtes du Roussillon Les Aspres',
                'Côtes du Roussillon Villages', 'Grand Roussillon', 'Maury', 'Muscat de Rivesaltes', 'Rivesaltes'},
        'IGP': {'COTE VERMEILLE', 'COTES CATALANES', 'COTES CATALANES PYRENEES ORIENTALES', "PAYS D'OC"},
        'VSIG': None,  # tous les vins sans IG
    },
}

wb = load_workbook(sys.argv[1])
ws = wb.active
entetes = [c.value for c in ws[1]]
col = entetes.index('pack') + 1 if 'pack' in entetes else ws.max_column + 1
ws.cell(1, col, 'pack')
i_siqo, i_app = entetes.index('siqo') + 1, entetes.index('appellation') + 1
n = collections.Counter()
for r in range(2, ws.max_row + 1):
    siqo, app = ws.cell(r, i_siqo).value, ws.cell(r, i_app).value
    packs = [p for p, d in PACKS.items() if siqo in d and (d[siqo] is None or app in d[siqo] or str(app).startswith('Côtes du Roussillon Villages'))]
    ws.cell(r, col, ', '.join(packs) or None)
    for p in packs:
        n[(p, siqo)] += 1
wb.save(sys.argv[2])
print(dict(n))
