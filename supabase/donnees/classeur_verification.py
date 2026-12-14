"""Classeur de vérification du référentiel : feuille 1 « BDD complète » sans codes douane ni interpro,
puis une feuille par vignoble (pack) avec tous les codes. Usage : python3 classeur_verification.py entree.xlsx sortie.xlsx [liste_produits_66.xlsx]
La liste des produits du Roussillon (fichier « Ensemble des codes vinicole par produits ») ajoute à la feuille
Roussillon trois colonnes de comparaison et les produits de la liste absents de la base INAO."""
import sys, re, unicodedata
from openpyxl import load_workbook, Workbook
from openpyxl.styles import Font, PatternFill

FEUILLES = {'Roussillon': '66', 'Vin de France': 'France'}  # nom de la feuille → pack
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


def norm(x):
    x = unicodedata.normalize('NFD', str(x or '')).encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', ' ', x).strip()


def liste_66(chemin):
    """Produits de la liste Roussillon : code INAO → nom, nom → code DRM"""
    lw = load_workbook(chemin, data_only=True)
    dr, drm = {}, {}
    for r in lw['DECLARATION RECOLTE & STOCKS'].iter_rows(values_only=True):
        for i, x in enumerate(r):
            if isinstance(x, str) and re.fullmatch(r'[123][BRS]\d{3}[A-Z0-9 ]*', x.strip()) and i and r[i - 1]:
                dr[x.strip()] = r[i - 1].strip()
    for r in lw['DRM DECLAVITI'].iter_rows(values_only=True):
        for i, x in enumerate(r):
            if isinstance(x, str) and re.fullmatch(r'[A-Z0-9]{2,4}/[A-Z]{1,2}', x.strip()) and i and r[i - 1]:
                drm[norm(r[i - 1])] = x.strip()
    drm[norm('Maury Tuilé')] = drm.get(norm('Maury Rouge (Maury Tuilé)'))
    return dr, drm


def interpro_66(nom):
    """Code interpro de la liste (feuille DAE-GAMMA) d'après le nom du produit"""
    n = norm(nom)
    regles = [('muscat de rivesaltes', '1010'), ('banyuls', '2011'), ('maury sec', '8733'), ('maury', '2019'), ('rivesaltes', '3012'),
              ('collioure blanc', '5734'), ('collioure', '8735'), ('villages', '8736'), ('roussillon blanc', '5739'),
              ('roussillon rose', '8738'), ('roussillon', '8737'), ('catalanes', '5852'), ('vermeille', '5852')]
    if 'grand roussillon' in n:
        return None
    if 'rancio' in n and ('catalanes' in n or 'vermeille' in n):
        return 'Aucun'
    return next((c for m, c in regles if m in n), None)


def comparer_66(ws, rows, chemin):
    dr, drm = liste_66(chemin)
    i_code, i_int = entetes.index('code_inao'), entetes.index('interpro_moins_2l')
    base = ws.max_column
    for j, t in enumerate(['ta liste', 'code DRM (ta liste)', 'interpro ta liste (si différent)'], 1):
        c = ws.cell(1, base + j, t)
        c.font, c.fill = Font(bold=True), PatternFill('solid', fgColor='F6D9C9')
        ws.column_dimensions[c.column_letter].width = (40, 14, 16)[j - 1]
    vus = set()
    for k, r in enumerate(rows, 2):
        code = str(r[i_code] or '')
        cle = code if code in dr else (code[:5] + ('L' if code[5:6] == 'L' else '') if code[:1] == '3' and code[5:6] in ('', ' ', 'L') else None)
        nom = dr.get(cle)
        if not nom:
            continue
        vus.add(cle)
        nn = norm(nom)
        d = drm.get(nn) or next((drm[x] for x in sorted(drm, key=len, reverse=True) if nn.startswith(x + ' ')), None)
        ip = interpro_66(nom)
        ws.cell(k, base + 1, nom)
        ws.cell(k, base + 2, d)
        if ip and str(r[i_int] or '') != ip:
            ws.cell(k, base + 3, ip)
    absents = [(c, n) for c, n in dr.items() if c not in vus]
    for c, n in absents:
        ligne = ws.max_row + 1
        ws.cell(ligne, 1, c)
        ws.cell(ligne, entetes.index('libelle') + 1, n)
        ws.cell(ligne, base + 1, n + ' (absent de la base INAO)')
        ws.cell(ligne, base + 2, drm.get(norm(n)))
        ws.cell(ligne, base + 3, interpro_66(n))
    ws.auto_filter.ref = ws.dimensions
    print('liste 66 :', len(vus), 'produits retrouvés, absents de la base :', absents)


ws = wb.active
ws.title = 'BDD complète'
remplir(ws, garde, donnees)
for nom, pack in FEUILLES.items():
    rows = [r for r in donnees if r[i_pack] and pack in str(r[i_pack]).split(', ')]
    f = wb.create_sheet(nom)
    remplir(f, list(range(len(entetes))), rows)
    if pack == '66' and len(sys.argv) > 3:
        comparer_66(f, rows, sys.argv[3])
    print(nom, len(rows))
wb.save(sys.argv[2])
print('BDD complète', len(donnees))
