"""Remet en casse normale (avec accents) les appellations et libellés écrits tout en majuscules
dans le référentiel viticole. Les codes et sigles (AOP, IGP, VSIG, VCI, codes DRM…) restent en majuscules.
Usage : python3 casse_referentiel.py entree.xlsx sortie.xlsx"""
import re, sys
from openpyxl import load_workbook

ACCENTS = {
    'COTES': 'Côtes', 'COTE': 'Côte', 'ARDECHE': 'Ardèche', 'ARIEGE': 'Ariège', 'RHONE': 'Rhône', 'HERAULT': 'Hérault',
    'PERIGORD': 'Périgord', 'DROME': 'Drôme', 'MONTELIMAR': 'Montélimar', 'MEDITERRANEE': 'Méditerranée', 'ISERE': 'Isère',
    'GRESIVAUDAN': 'Grésivaudan', 'CEVENNES': 'Cévennes', 'CITE': 'Cité', 'COMTE': 'Comté', 'COMTES': 'Comtés',
    'BEZIERS': 'Béziers', 'CEZE': 'Cèze', 'ENSERUNE': 'Ensérune', 'SAONE': 'Saône', 'VALLEE': 'Vallée',
    'PRINCIPAUTE': 'Principauté', 'VICOMTE': 'Vicomté', 'DOREE': 'Dorée', 'OCEAN': 'Océan', 'REVEE': 'Rêvée', 'ILE': 'Île',
    'RE': 'Ré', 'OLERON': 'Oléron', 'NIEVRE': 'Nièvre', 'VENDEE': 'Vendée', 'BERANGE': 'Bérange', 'BENOVIE': 'Bénovie',
    'DESERT': 'Désert', 'THEZAC': 'Thézac', 'URFE': 'Urfé', 'DOME': 'Dôme', 'BEAUTE': 'Beauté', 'PYRENEES': 'Pyrénées',
    'LEZE': 'Lèze', 'ALLOBROGES': 'Allobroges', 'CHARITE': 'Charité', 'GENOVESE': 'Genovese',
}
PETITS = {'DE', 'DU', 'DES', 'LA', 'LE', 'LES', 'ET', 'SUR', 'EN', 'AUX', 'AU'}
SIGLES = {'AOP', 'IGP', 'VSIG', 'VCI', 'VDB', 'AGC', 'IG', 'AO', 'JV', 'VDN', 'II', 'III', 'CPG'}
MOTS = {'rose': 'rosé', 'surmuris': 'surmûris', 'surmuri': 'surmûri', 'qualite': 'qualité', 'qualte': 'qualité',
        'passerilles': 'passerillés', 'petillant': 'pétillant', 'perle': 'perlé', 'geographique': 'géographique',
        'rape': 'râpé', 'age': 'âge', 'tuile': 'tuilé', 'ambre': 'ambré', 'liqueur,': 'liqueur,'}
COULEURS = {'BLANC': 'blanc', 'ROSE': 'rosé', 'ROUGE': 'rouge', 'GRIS': 'gris'}


def majuscules(v):
    if not isinstance(v, str):
        return False
    t = v.replace('Multi CPG', '').replace('Vin Sans IG', '')
    return bool(re.search('[A-Z]{2}', t)) and t == t.upper()


def mot_propre(m, premier):
    if m in SIGLES:
        return m
    if '-' in m:
        return '-'.join(mot_propre(x, premier and i == 0) if x else x for i, x in enumerate(m.split('-')))
    if m.startswith(("D'", "L'")):
        return m[0].lower() + "'" + mot_propre(m[2:], True)
    if m in PETITS and not premier:
        return m.lower()
    if m in ACCENTS:
        return ACCENTS[m]
    return m[:1] + m[1:].lower()


def nom_propre(t):
    t = re.sub(r'\s*-\s*', '-', re.sub(r'\s+', ' ', t.strip()))
    return ' '.join(mot_propre(m, i == 0) for i, m in enumerate(t.split(' ')))


def phrase(t, premier_maj=False):
    """Texte courant : minuscules, accents, sigles gardés"""
    mots = []
    for i, m in enumerate(re.sub(r'\s+', ' ', t.strip()).split(' ')):
        if m in SIGLES:
            mots.append(m)
            continue
        b = m.lower()
        b = MOTS.get(b, b)
        if b.startswith("'") and b[1:].rstrip("'") in MOTS:
            b = "'" + MOTS[b[1:].rstrip("'")] + "'"
        mots.append(b)
    s = ' '.join(mots)
    return s[:1].upper() + s[1:] if premier_maj else s


def libelle_igp(app, lib, cepage):
    """« PAYS D'OC VIN MOUSSEUX DE QUALITE BLANC MUSC.PTS.G » → « Pays d'Oc vin mousseux de qualité blanc Muscat à petits grains blanc »"""
    import unicodedata
    sans = lambda x: unicodedata.normalize('NFD', x).encode('ascii', 'ignore').decode().upper()
    l = re.sub(r'\s+', ' ', lib.strip())
    a = sans(re.sub(r'\s+', ' ', app.strip()))
    reste = l[len(a):].strip() if l.startswith(a) else l
    nom = nom_propre(a) if l.startswith(a) else ''
    mots = reste.split(' ') if reste else []
    # complément de nom (ex. HAUTE GARONNE) avant la couleur ou la mention
    i = 0
    while i < len(mots) and mots[i] not in COULEURS and mots[i] not in ('VIN', 'MOUSSEUX', 'RANCIO', 'PRIMEUR'):
        i += 1
    complement = ' '.join(mot_propre(m, False) for m in mots[:i]) if i else ''
    j = i
    while j < len(mots) and mots[j] not in COULEURS:
        j += 1
    mention = phrase(' '.join(mots[i:j])) if j > i else ''
    mention = re.sub(r'^(vin )?(de raisins? surmûris)', r'vin de raisins surmûris', mention)
    mention = re.sub(r'^(vin )?mousseux (de )?qualité', 'vin mousseux de qualité', mention)
    couleur = COULEURS.get(mots[j], '') if j < len(mots) else ''
    queue = mots[j + 1:]
    if cepage and cepage not in ('N/A',):
        fin = 'multicépage' if cepage.lower().startswith('multi') else cepage
    else:
        fin = phrase(' '.join(queue)) if queue else ''
    morceaux = [x for x in [nom or nom_propre(a), complement, mention, couleur, fin] if x]
    return ' '.join(morceaux)


def main(entree, sortie):
    wb = load_workbook(entree)
    ws = wb['BDD complète']
    h = [c.value for c in ws[1]]
    I = {k: i for i, k in enumerate(h)}
    propres = {}
    for row in ws.iter_rows(min_row=2):
        code = row[I['code_inao']].value
        siqo, app, lib = row[I['siqo']].value, row[I['appellation']].value, row[I['libelle']].value
        cep = row[I['cepage']].value if 'cepage' in I else None
        coul = row[I['couleur']].value if 'couleur' in I else None
        if majuscules(lib):
            if siqo == 'IGP' and isinstance(app, str):
                lib2 = libelle_igp(app, lib, cep)
            elif siqo == 'VSIG' and isinstance(lib, str) and lib.startswith('Vin Sans IG') and cep and cep != 'N/A':
                lib2 = f"Vin sans IG {(coul or '').lower()} {cep}".replace('  ', ' ')
            else:
                lib2 = phrase(lib, True)
            row[I['libelle']].value = lib2
        lib = row[I['libelle']].value
        if isinstance(lib, str):
            lib = re.sub(r'^VIN APTE ', 'Vin apte ', lib)
            m = re.match(r'^Vin (sans|Avec) IG (BL|RG|RS) (.*)$', lib)
            if m:
                c = {'BL': 'blanc', 'RG': 'rouge', 'RS': 'rosé'}[m.group(2)]
                fin = cep if cep and cep != 'N/A' else nom_propre(m.group(3))
                lib = f"Vin {m.group(1).lower()} IG {c} {fin}"
            m = re.match(r"^(\S.*?) ([A-Z][A-Z.]+(?: [A-Z.]+)*)$", lib)
            if siqo == 'IGP' and m and cep and cep != 'N/A' and m.group(2) == m.group(2).upper() and len(m.group(2)) > 2:
                lib = re.sub(r' (BLANC|ROSE|ROUGE) ', lambda x: ' ' + COULEURS[x.group(1)] + ' ', ' ' + m.group(1) + ' ').strip() + ' ' + cep
            row[I['libelle']].value = lib
        if majuscules(app) and app not in SIGLES:
            row[I['appellation']].value = nom_propre(app)
        propres[code] = (row[I['appellation']].value, row[I['libelle']].value)
    # Feuilles des packs : mêmes noms que la BDD complète
    for f in wb.worksheets[1:]:
        hh = [c.value for c in f[1]]
        if 'code_inao' not in hh:
            continue
        J = {k: i for i, k in enumerate(hh)}
        for row in f.iter_rows(min_row=2):
            code = row[J['code_inao']].value
            if code in propres:
                if 'libelle' in J:
                    row[J['libelle']].value = propres[code][1]
                if 'appellation' in J:
                    row[J['appellation']].value = propres[code][0]
            elif 'libelle' in J and majuscules(row[J['libelle']].value):
                row[J['libelle']].value = phrase(row[J['libelle']].value, True)
    wb.save(sortie)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
