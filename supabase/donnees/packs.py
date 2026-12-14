"""Ajoute les colonnes « vignoble » et « pack » au référentiel viticole.
Le vignoble vient de la base interpro (AOP) ou de la table IGP ci-dessous ; un pack regroupe des vignobles.
Usage : python3 packs.py entree.xlsx bdd_interpro.xlsx sortie.xlsx"""
import sys, collections, unicodedata, re
from openpyxl import load_workbook
from openpyxl.styles import Font

# Le pack Languedoc reprendra aussi l'IGP Pays d'Oc (vignoble Languedoc-Roussillon)
PACKS = {'66': ['Roussillon', 'Languedoc-Roussillon'], 'France': ['Vin de France']}

# IGP : préfixe du nom → vignoble. « ? » = rattachement à vérifier.
IGP = [
    ('COTE VERMEILLE', 'Roussillon'), ('COTES CATALANES', 'Roussillon'),
    ("PAYS D'OC", 'Languedoc-Roussillon'), ('TERRES DU MIDI', 'Languedoc'), ('LE PAYS CATHARE', 'Languedoc'),
    ('AUDE', 'Languedoc'), ('CEVENNES', 'Languedoc'), ('CITE DE CARCASSONNE', 'Languedoc'), ("COTEAUX D'ENSERUNE", 'Languedoc'),
    ('COTEAUX DE BEZIERS', 'Languedoc'), ('COTEAUX DE CEZE', 'Languedoc'), ('COTEAUX DE NARBONNE', 'Languedoc'),
    ('COTEAUX DE PEYRIAC', 'Languedoc'), ('COTEAUX DU PONT DU GARD', 'Languedoc'), ('COTES DE THAU', 'Languedoc'),
    ('COTES DE THONGUE', 'Languedoc'), ('GARD', 'Languedoc'), ("HAUTE VALLEE DE L'AUDE", 'Languedoc'),
    ("HAUTE VALLEE DE L'ORB", 'Languedoc'), ("PAYS D'HERAULT", 'Languedoc'), ('SAINT-GUILHEM-LE-DESERT', 'Languedoc'),
    ('SABLE DE CAMARGUE', 'Languedoc'), ('VALLEE DU PARADIS', 'Languedoc'), ('VALLEE DU TORGAN', 'Languedoc'),
    ("VICOMTE D'AUMELAS", 'Languedoc'),
    ('ALPES DE HAUTE PROVENCE', 'Provence'), ('ALPES MARITIMES', 'Provence'), ('ALPILLES', 'Provence'),
    ('BOUCHES-DU', 'Provence'), ('HAUTES-ALPES', 'Provence'), ('MAURES', 'Provence'), ('MONT CAUME', 'Provence'),
    ('VAR', 'Provence'), ('MEDITERRANEE', 'Provence ?'),
    ('ARDECHE', 'Rhône'), ('COLLINES RHODANIENNES', 'Rhône'), ('COMTES RHODANIENS', 'Rhône'), ('COTEAUX DES BARONNIES', 'Rhône'),
    ('DROME', 'Rhône'), ('VAUCLUSE', 'Rhône'),
    ('AGENAIS', 'Sud-Ouest'), ('ARIEGE', 'Sud-Ouest'), ('AVEYRON', 'Sud-Ouest'), ('COMTE TOLOSAN', 'Sud-Ouest'),
    ('COTEAUX DE GLANES', 'Sud-Ouest'), ('COTES DE GASCOGNE', 'Sud-Ouest'), ('COTES DU LOT', 'Sud-Ouest'), ('COTES DU TARN', 'Sud-Ouest'),
    ('GERS', 'Sud-Ouest'), ('LANDES', 'Sud-Ouest'), ('LAVILLEDIEU', 'Sud-Ouest'), ('PERIGORD', 'Sud-Ouest ?'),
    ('THEZAC-PERRICARD', 'Sud-Ouest'), ('PAYS DE BRIVE', 'Sud-Ouest ?'), ('HAUTE-VIENNE', 'Sud-Ouest ?'),
    ('ATLANTIQUE', 'Bordeaux ?'), ('CHARENTAIS', 'Charentes'),
    ('VAL DE LOIRE', 'Loire'), ("COTEAUX DU CHER ET DE L'ARNON", 'Loire'), ('COTES DE LA CHARITE', 'Loire'),
    ('PUY DE DOME', 'Loire ?'), ('URFE', 'Loire ?'),
    ("COTEAUX DE L'AUXOIS", 'Bourgogne'), ('COTEAUX DE TANNAY', 'Bourgogne'), ('YONNE', 'Bourgogne'),
    ('SAINTE MARIE LA BLANCHE', 'Bourgogne'), ('SAONE', 'Bourgogne ?'),
    ('FRANCHE-COMTE', 'Jura'), ('VIN DES ALLOBROGES', 'Savoie'), ("COTEAUX DE L'AIN", 'Savoie ?'), ('ISERE', 'Savoie ?'),
    ('VINS DE PAYS DU HAUT RHIN', 'Alsace'), ('HAUTE MARNE', 'Champagne ?'), ('COTEAUX DE COIFFY', 'Champagne ?'),
    ('COTES DE MEUSE', 'Autre région française'), ('CALVADOS', 'Autre région française'), ('ILE', 'Autre région française ?'),
]


def norm(s):
    s = unicodedata.normalize('NFD', str(s or '')).encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', ' ', s).strip()


def propre(v):
    """« AOP SUD OUEST » → « Sud-Ouest »"""
    v = re.sub(r'^(AOP|IGP)\s+', '', v.strip()).lower()
    return {'sud ouest': 'Sud-Ouest', 'sud-ouest': 'Sud-Ouest', 'rhone': 'Rhône', 'autre region francaise': 'Autre région française',
            'vin de france': 'Vin de France', 'pineau des charentes': 'Pineau des Charentes'}.get(v, v[0].upper() + v[1:])


# Vignoble des AOP d'après la base interpro (majorité par appellation)
bdd = collections.defaultdict(collections.Counter)
for r in load_workbook(sys.argv[2], read_only=True).active.iter_rows(min_row=2, values_only=True):
    if r[0] and r[4] and str(r[4]).startswith('AOP'):
        bdd[norm(r[0])][propre(r[4])] += 1
bdd = {k: v.most_common(1)[0][0] for k, v in bdd.items()}


# AOP absentes de la base interpro : début du nom → vignoble
AOP = [('Grand Roussillon', 'Roussillon'), ('Alsace', 'Alsace'), ('Champagne', 'Champagne'), ('Côtes de Blaye', 'Bordeaux'),
       ('Vin de Corse', 'Corse'), ('Les Baux de Provence', 'Provence'), ("Vin destiné à l'élaboration de Cognac", 'Charentes'),
       ("Vin destiné à l'élaboration d'Armagnac", 'Sud-Ouest'), ("Vin destiné à l'élaboration de Bas Armagnac", 'Sud-Ouest'),
       ("Vin destiné à l'élaboration de Blanche Armagnac", 'Sud-Ouest'), ("Vin destiné à l'élaboration de Haut Armagnac", 'Sud-Ouest'),
       ('Floc de Gascogne', 'Sud-Ouest'), ('Côtes de Millau', 'Sud-Ouest'), ('Estaing', 'Sud-Ouest'), ('Corrèze', 'Sud-Ouest ?'), ('Clos de Vougeot', 'Bourgogne'), ('Romanée-Conti', 'Bourgogne'), ('Blagny', 'Bourgogne'), ('Griotte-Chambertin', 'Bourgogne'),
       ('Château-Chalon', 'Jura'), ('Chateauneuf-du', 'Rhône'), ('Blaye', 'Bordeaux')]


# Appellations tronquées dans la source (« Côtes » pour Côtes du Jura…) : le vrai nom est repris du libellé
TRONQUEES = [('Côtes du Jura', 'Jura'), ('Coteaux Bourguignons', 'Bourgogne'), ('Clairette de Die', 'Rhône'),
             ('Crémant de Bourgogne', 'Bourgogne'), ('Crémant Bourgogne', 'Bourgogne'), ('Vin de Savoie', 'Savoie')]


def reparer(app, libelle):
    if app not in ('Côtes', 'Coteaux', 'Clairette', 'Crémant', 'Vin'):
        return app, None
    lib = norm(libelle)
    for nom, vg in TRONQUEES:
        if norm(nom) in lib:
            return nom.replace('Crémant Bourgogne', 'Crémant de Bourgogne'), vg
    return app, None


def vignoble_aop(app):
    for p, vg in AOP:
        if str(app).startswith(p):
            return vg
    n = norm(app)
    if n in bdd:
        return bdd[n]
    # plus long nom de la base qui commence l'appellation, ou l'inverse
    # (seulement dans ce sens : un nom court comme « Côtes » ne doit pas prendre le vignoble d'un nom long)
    cands = sorted((k for k in bdd if n.startswith(k + ' ')), key=len, reverse=True)
    return bdd[cands[0]] if cands else None


wb = load_workbook(sys.argv[1])
ws = wb.active
entetes = [c.value for c in ws[1]]
for nom in ('pack', 'vignoble'):
    if nom in entetes:
        ws.delete_cols(entetes.index(nom) + 1)
        entetes = [c.value for c in ws[1]]
i_app = entetes.index('appellation') + 1
ws.insert_cols(i_app + 1)
ws.cell(1, i_app + 1, 'vignoble').font = Font(bold=True)
col_pack = ws.max_column + 1
ws.cell(1, col_pack, 'pack').font = Font(bold=True)
i_siqo = entetes.index('siqo') + 1
i_lib = entetes.index('libelle') + 2  # décalé par la colonne vignoble insérée
manque, n = collections.Counter(), collections.Counter()
for r in range(2, ws.max_row + 1):
    siqo, app = ws.cell(r, i_siqo).value, ws.cell(r, i_app).value
    if siqo == 'AOP':
        app2, v = reparer(app, ws.cell(r, i_lib).value)
        if app2 != app:
            ws.cell(r, i_app, app2)
        v = v or vignoble_aop(app2)
    elif siqo == 'IGP':
        v = next((vg for p, vg in IGP if str(app).upper().startswith(p)), None)
    elif siqo == 'VSIG':
        v = 'Vin de France'
    else:
        v = None
    if not v and siqo:
        manque[(siqo, app)] += 1
    ws.cell(r, i_app + 1, v)
    packs = [p for p, vs in PACKS.items() if v and v.rstrip(' ?') in vs]
    ws.cell(r, col_pack, ', '.join(packs) or None)
    n[v] += 1
    for p in packs:
        n['pack ' + p] += 1
ws.column_dimensions[ws.cell(1, i_app + 1).column_letter].width = 22
wb.save(sys.argv[3])
for k, v in sorted(n.items(), key=lambda x: -x[1]):
    print(k, v)
print('SANS VIGNOBLE', len(manque), list(manque)[:40])
