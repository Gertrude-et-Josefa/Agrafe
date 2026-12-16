"""BDD complète : complète les cases vides.
- SIQO « Autre » pour les lignes hors appellation (lies, rebêche, VDRA, VNC) ;
- type des vins de paille, vins destinés à la distillation, Floc, Vin de France ;
- appellation et vignoble des VCI et VDB, repris du produit auquel ils sont destinés (même code d'appellation INAO).
Usage : python3 completer_bdd.py entree.xlsx sortie.xlsx"""
import re, sys
from openpyxl import load_workbook


def type_manquant(code, app, lib):
    l = lib.lower()
    if 'paille' in l or 'passerill' in l:
        return 'Vin de raisins passerillés'
    if 'cognac' in l or 'armagnac' in l:
        return 'Vin destiné à la distillation'
    if app.startswith('Floc'):
        return 'Vin de liqueur'
    if code.startswith('4'):
        return 'Vin tranquille'
    return None


def main(entree, sortie):
    wb = load_workbook(entree)
    ws = wb['BDD complète']
    h = [c.value for c in ws[1]]
    K = {k: i + 1 for i, k in enumerate(h)}
    rows = list(ws.iter_rows(min_row=2, values_only=True))
    par_app = {}
    for r in rows:
        if r[0] and r[2] not in ('VCI', 'VDB') and r[1]:
            par_app.setdefault(str(r[0])[:5], (r[2], r[3]))
    n = {'siqo': 0, 'type': 0, 'vci': 0}
    restes = []
    for i in range(2, ws.max_row + 1):
        code = str(ws.cell(i, K['code_inao']).value or '')
        app = ws.cell(i, K['appellation']).value or ''
        lib = ws.cell(i, K['libelle']).value or ''
        if not code:
            continue
        if ws.cell(i, K['siqo']).value in (None, '') and code in ('LIES', 'REBECHE', 'VDRA', 'VNC'):
            ws.cell(i, K['siqo']).value = 'Autre'
            n['siqo'] += 1
        if ws.cell(i, K['type']).value in (None, '') and ws.cell(i, K['siqo']).value != 'Autre':
            t = type_manquant(code, app, lib)
            if t:
                ws.cell(i, K['type']).value = t
                n['type'] += 1
        if app in ('VCI', 'VDB'):
            d = par_app.get(code[:5])
            if not d and re.search(r'Savoie|VdS', lib):
                # Tout le bloc Vin de Savoie porte « VCI » ou « VDB » en appellation : on repart du libellé
                d = ('Roussette de Savoie' if 'Roussette de Savoie' in lib else 'Vin de Savoie', 'Savoie')
            if d:
                ws.cell(i, K['appellation']).value = d[0]
                if not ws.cell(i, K['vignoble']).value:
                    ws.cell(i, K['vignoble']).value = d[1]
                if app == 'VCI' and not ws.cell(i, K['type']).value:
                    ws.cell(i, K['type']).value = 'VCI'
                n['vci'] += 1
            else:
                restes.append((code, lib))
    # Appellations IGP tronquées dans la source
    for i in range(2, ws.max_row + 1):
        app = ws.cell(i, K['appellation']).value
        if app == 'Île':
            ws.cell(i, K['appellation']).value = 'Île de Beauté'
            ws.cell(i, K['vignoble']).value = 'Corse'
        elif app == 'Saône':
            ws.cell(i, K['appellation']).value = 'Saône et Loire'
            ws.cell(i, K['vignoble']).value = 'Bourgogne'
    # Vignobles incertains (« ? ») : même vignoble que les AOP du secteur
    secteur = {
        "Coteaux de l'Ain": 'Autre région française',  # comme le Bugey
        'Isère': 'Savoie',  # comme le Vin de Savoie
        'Périgord': 'Bergerac', 'Pays de Brive': 'Bergerac', 'Corrèze': 'Bergerac', 'Haute-Vienne': 'Bergerac',
        'Urfé': 'Loire', 'Puy de Dôme': 'Loire',  # comme Côte Roannaise, Côtes du Forez, Côtes d'Auvergne
        'Méditerranée Comté de Grignan': 'Rhône', 'Méditerranée Coteaux de Montélimar': 'Rhône',  # comme Grignan-les-Adhémar
        'Méditerranée': 'Provence', 'Atlantique': 'Bordeaux', 'Haute Marne': 'Champagne', 'Coteaux de Coiffy': 'Champagne',
    }
    for i in range(2, ws.max_row + 1):
        vg = ws.cell(i, K['vignoble']).value
        if isinstance(vg, str) and vg.endswith('?'):
            app = ws.cell(i, K['appellation']).value or ''
            cle = next((k for k in sorted(secteur, key=len, reverse=True) if app == k or app.startswith(k + ' ')), None)
            ws.cell(i, K['vignoble']).value = secteur[cle] if cle else vg
    wb.save(sortie)
    print(n, 'VCI/VDB sans produit trouvé :', restes)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
