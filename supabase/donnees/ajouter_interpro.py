# Ajoute au référentiel viticole les codes vinicoles interprofessionnels (DAE, Gamma)
# pour chaque contenant, et complète le NC8 quand il manque.
# Source unique : le fichier « Codes vinicoles interprofessionnels » fourni (.xls ou .xlsx :
# libellé, code NC, code interpro, date de début de validité).
# Un code n'est retenu que si le nom du produit Gamma se retrouve dans le libellé
# ou l'appellation de la ligne, avec une couleur compatible. Les codes « autres … »
# (regroupements sans nom d'appellation) ne sont jamais attribués d'office : ils vont
# dans le rapport, à vérifier. Rien n'est déduit.
import csv, re, sys, unicodedata, datetime, collections

entree, gamma_xlsx, sortie, rapport = sys.argv[1:5]
# facultatif : base interprofessionnelle (appellation → vignoble) pour les codes de regroupement régionaux
bdd_xlsx = sys.argv[5] if len(sys.argv) > 5 else None

def norm(s):
    s = unicodedata.normalize('NFD', str(s or '')).encode('ascii', 'ignore').decode().lower()
    return re.sub(r"[^a-z0-9]+", ' ', s).strip()

# ---------------------------------------------------------------- lecture Gamma
TRANCHES = {'excedant p': 'moins_2l', 'de 2': '2_10l', 'excedant 10': 'plus_10l'}
def feuilles(chemin):
    """(titre, lignes) de chaque feuille, .xls ou .xlsx"""
    if chemin.lower().endswith('.xls'):
        import xlrd
        b = xlrd.open_workbook(chemin)
        for sh in b.sheets():
            lignes = []
            for i in range(sh.nrows):
                v = []
                for j in range(min(4, sh.ncols)):
                    c = sh.cell(i, j)
                    if c.ctype == xlrd.XL_CELL_EMPTY or (c.ctype == xlrd.XL_CELL_TEXT and not c.value.strip()):
                        v.append(None)
                    elif j == 3 and c.ctype == xlrd.XL_CELL_NUMBER:
                        v.append(xlrd.xldate_as_datetime(c.value, b.datemode))
                    else:
                        v.append(c.value)
                lignes.append(v)
            yield sh.name, lignes
    else:
        import openpyxl
        for ws in openpyxl.load_workbook(chemin, read_only=True, data_only=True).worksheets:
            yield ws.title, list(ws.iter_rows(values_only=True))

def texte_nombre(v):
    """22042222.0, '22042222.0' ou '22042222' → '22042222'"""
    s = str(v).strip()
    try:
        return str(int(float(s)))
    except ValueError:
        return s

gamma = []
for titre, rangees in feuilles(gamma_xlsx):
    t = norm(titre)
    if 'eaux de vie' in t:
        continue
    tranches = ['moins_2l', '2_10l', 'plus_10l'] if 'mousseux' in t else [v for k, v in TRANCHES.items() if k in t]
    section = ''
    for r in rangees:
        a, b, c, d = (list(r) + [None] * 4)[:4]
        if a and b is None and c is None:
            if 'codes vinicoles' not in norm(a):
                section = str(a)
            continue
        if b is None or str(a).startswith('Lib'):
            continue
        nc = texte_nombre(b)
        code = texte_nombre(c)
        if isinstance(d, datetime.datetime):
            date = d.date()
        else:
            try:
                date = datetime.datetime.strptime(str(d).strip(), '%d/%m/%Y').date()
            except ValueError:
                try:
                    date = (datetime.datetime(1899, 12, 30) + datetime.timedelta(days=float(d))).date()
                except (TypeError, ValueError):
                    date = datetime.date(1900, 1, 1)
        s = norm(section)
        siqo = {'VSIG'} if 'vsig' in s else {'AOP', 'IGP'} if ('aop' in s and 'igp' in s) or 'mousseux' in t and 'aop' not in s else {'AOP'} if 'aop' in s else {'IGP'} if 'igp' in s else {'AOP', 'IGP', 'VSIG'}
        if 'mousseux' in t:
            siqo = {'AOP'}
        coul_section = {'Blanc'} if 'blancs' in s else {'Rouge', 'Rosé'} if 'rouges' in s else None
        for tr in tranches:
            gamma.append({'libelle': str(a).strip(), 'nc': nc, 'code': code, 'date': date, 'tranche': tr,
                          'siqo': siqo, 'coul_section': coul_section, 'mousseux': 'mousseux' in t, 'section': section})

VIDES = set('de du des la le les d l et ou en y compris dont sans precision aop aoc igp vin vins a au aux sur sous communale communales grand cru'.split())
PETITS = set('de du des la le les d l et a'.split())
COULEURS = {'blanc': 'Blanc', 'blancs': 'Blanc', 'rouge': 'Rouge', 'rouges': 'Rouge', 'rose': 'Rosé', 'roses': 'Rosé'}

def analyse(lib):
    """Variantes de nom (jetons significatifs) et couleurs d'un libellé Gamma."""
    n = norm(re.sub(r'\([^)]*\)', ' ', lib))
    couleurs = {COULEURS[m] for m in n.split() if m in COULEURS}
    generique = n.startswith('autre') or n.startswith('vins a igp') or n.startswith('vins du') or ' sans indication' in n
    variantes = []
    for part in re.split(r',| et ', n):
        jetons = [m for m in part.split() if m not in VIDES and m not in COULEURS]
        if jetons:
            variantes.append(jetons)
    return variantes, couleurs, generique

def entre_parentheses(lib):
    """Appellations citées entre parenthèses : « Autres Provence blanc (Bellet, Palette, Baux de Pce…) »"""
    items = []
    for bloc in re.findall(r'\(([^)]*)\)', lib):
        for it in re.split(r',|\+|;| et ', bloc):
            t = norm(it).replace('pce', 'provence')
            t = re.sub(r'\bst\b', 'saint', t)
            if t and not re.search(r'compris|sans precision|de 15|a 22', t):
                items.append(t)
    return items

for g in gamma:
    g['variantes'], g['couleurs'], g['generique'] = analyse(g['libelle'])
    g['cites'] = entre_parentheses(g['libelle'])

def detail(code):
    return not code.endswith('000')

# ---------------------------------------------------------------- correspondance
lignes = list(csv.DictReader(open(entree, encoding='utf-8')))
champs = list(lignes[0].keys())
for tr in ('moins_2l', '2_10l', 'plus_10l'):
    if f'interpro_{tr}' not in champs:
        champs.append(f'interpro_{tr}')

par_tranche = collections.defaultdict(list)
for g in gamma:
    par_tranche[g['tranche']].append(g)

# ---------------------------------------------------------------- vignobles (base interprofessionnelle)
VIGNOBLE = {}
if bdd_xlsx:
    import openpyxl
    for r in list(openpyxl.load_workbook(bdd_xlsx, read_only=True).worksheets[0].iter_rows(values_only=True))[1:]:
        if r[0] and r[4]:
            if str(r[4]).startswith('AOP'):
                VIGNOBLE[norm(r[0]).replace('1er cru', 'premier cru')] = r[4]
def vignoble_de(app):
    a = norm(app).replace('1er cru', 'premier cru')
    if a in VIGNOBLE:
        return VIGNOBLE[a]
    # même début de nom (« Alsace grand cru Brand » → « Alsace grand cru … ») et un seul vignoble possible
    for k in (3, 2, 1):
        debut = ' '.join(a.split()[:k])
        if len(debut) < 5:
            continue
        v = {vg for nom, vg in VIGNOBLE.items() if nom == debut or nom.startswith(debut + ' ')}
        if len(v) == 1:
            return v.pop()
    return None

REGIONS = [  # vignoble → regroupement propre à la région (avant le regroupement national)
    ('AOP ALSACE', r'^autres alsace'),
    ('AOP LOIRE', r'val de loire'),
    ('AOP LANGUEDOC', r'^autres aop du languedoc$'),
    ('AOP ROUSSILLON', r'^autres aop du languedoc roussillon$'),
]
NATIONAL = r'^autres? (aop|vins) .*francais'
def regional(l, tr, nc8, mousseux):
    vg = vignoble_de(l['appellation'])
    vdn = re.search(r'doux naturel|liqueur', norm(l.get('type', ''))) or re.search(r'ambre|tuile|grenat|rancio|hors d age', norm(l['libelle']))
    cand = []
    for g in par_tranche[tr]:
        if not g['generique'] or 'AOP' not in g['siqo'] or g['mousseux'] != mousseux or g['cites']:
            continue
        if nc8 and g['nc'] != nc8:
            continue
        if l['couleur'] and g['coul_section'] and l['couleur'] not in g['coul_section']:
            continue
        if g['couleurs'] and l['couleur'] and l['couleur'] not in g['couleurs']:
            continue
        n_ = norm(g['libelle'])
        if 'union europeenne' in n_ or n_.endswith(' ue'):
            continue
        # plus de 15° : seulement pour les vins doux naturels et vins de liqueur
        fort = 'superieur a 15' in norm(g['section']) or re.search(r'15 a 22|plus de 15|doux naturel', n_)
        if bool(fort) != bool(vdn):
            continue
        prio = next((i for i, (v, motif) in enumerate(REGIONS) if v == vg and re.search(motif, n_)), None)
        if prio is None:
            if not re.search(NATIONAL, n_):
                continue
            prio = 99 if not vdn or 'doux naturel' in n_ else 98
        cand.append((prio, g))
    if not cand:
        return None
    cand.sort(key=lambda c: (c[0], -int(c[1]['date'].strftime('%Y%m%d'))))
    meilleurs = [c for c in cand if c[0] == cand[0][0]]
    codes = {c[1]['code'] for c in meilleurs}
    if len(codes) > 1:
        rap.append([l['code_inao'], l['libelle'], tr, 'ambigu', ' | '.join(f"{c[1]['libelle']} {c[1]['nc']} {c[1]['code']}" for c in meilleurs)])
        return None
    return cand[0][1]

stats = collections.Counter()
rap = []
for l in lignes:
    if l['siqo'] not in ('AOP', 'IGP', 'VSIG'):
        continue
    jetons_ligne = norm(l['libelle'] + ' ' + l['appellation']).split()
    # le nom Gamma doit commencer comme l'appellation (« Roussillon » ne vaut pas pour « Grand Roussillon »)
    debut = [m for m in norm(l['appellation'] or l['libelle']).split() if m not in PETITS][:1]
    # vendanges tardives, grains nobles : codes de mention à part, jamais attribués d'office
    if re.search(r'vendanges tardives|grains nobles', norm(l['libelle'])):
        stats['mention'] += 1
        rap.append([l['code_inao'], l['libelle'], '', 'à vérifier', 'vendanges tardives ou grains nobles'])
        continue
    mousseux = 'mousseux' in norm(l.get('type', '')) or re.search(r'cremant|mousseux|petillant', norm(l['libelle']))
    for tr in ('moins_2l', '2_10l', 'plus_10l'):
        nc8 = l.get(f'nc8_{tr}', '')
        cand = []
        for g in par_tranche[tr]:
            if l['siqo'] not in g['siqo'] or bool(mousseux) != g['mousseux']:
                continue
            if nc8 and g['nc'] != nc8:
                continue
            if l['couleur'] and g['coul_section'] and l['couleur'] not in g['coul_section']:
                continue
            if g['couleurs'] and l['couleur'] and l['couleur'] not in g['couleurs']:
                continue
            if g['generique']:
                # regroupement qui nomme l'appellation entre parenthèses : c'est son code
                app = re.sub(r'\bst\b', 'saint', norm(l['appellation']))
                if l['siqo'] == 'AOP' and any(app == it or app.startswith(it + ' ') for it in g['cites']):
                    cand.append((10, bool(g['couleurs']), detail(g['code']), g['date'], g))
                continue
            # chaque jeton du nom Gamma doit se retrouver (début de mot) dans la ligne
            score = 0
            for v in g['variantes']:
                if debut and not v[0].startswith(debut[0][:4]) and not debut[0].startswith(v[0][:4]):
                    continue
                if all(any(j.startswith(m) for j in jetons_ligne) for m in v):
                    score = max(score, len(v))
            if score:
                cand.append((score, bool(g['couleurs']), detail(g['code']), g['date'], g))
        if not cand and l['siqo'] == 'AOP' and vignoble_de(l['appellation']):
            g = regional(l, tr, nc8, bool(mousseux))
            if g:
                l[f'interpro_{tr}'] = g['code']
                stats['regional'] += 1
                if not nc8:
                    l[f'nc8_{tr}'] = g['nc']
                    stats['nc8_ajoute'] += 1
                rap.append([l['code_inao'], l['libelle'], tr, 'regroupement', f"{vignoble_de(l['appellation'])} : {g['libelle']} {g['nc']} {g['code']}"])
                continue
        if not cand:
            stats['sans'] += 1
            continue
        cand.sort(key=lambda c: (c[0], c[1], c[2], c[3]), reverse=True)
        meilleur = cand[0]
        rivaux = [c for c in cand[1:] if c[:3] == meilleur[:3] and c[4]['code'] != meilleur[4]['code'] and c[4]['nc'] == meilleur[4]['nc']]
        g = meilleur[4]
        if rivaux:
            stats['ambigu'] += 1
            rap.append([l['code_inao'], l['libelle'], tr, 'ambigu', ' | '.join(f"{c[4]['libelle']} {c[4]['nc']} {c[4]['code']}" for c in [meilleur] + rivaux)])
            continue
        l[f'interpro_{tr}'] = g['code']
        stats['interpro'] += 1
        if not nc8:
            l[f'nc8_{tr}'] = g['nc']
            stats['nc8_ajoute'] += 1
        rap.append([l['code_inao'], l['libelle'], tr, 'retenu', f"{g['libelle']} {g['nc']} {g['code']}"])

w = csv.DictWriter(open(sortie, 'w', encoding='utf-8', newline=''), fieldnames=champs)
w.writeheader()
w.writerows(lignes)
r = csv.writer(open(rapport, 'w', encoding='utf-8', newline=''), delimiter=';')
r.writerow(['Code INAO', 'Libellé', 'Contenant', 'Résultat', 'Ligne Gamma'])
r.writerows(rap)
print(dict(stats))
