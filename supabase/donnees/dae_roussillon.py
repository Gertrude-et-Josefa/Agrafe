"""Feuille Roussillon : complète les codes DAE (catégorie accise, NC8, interpro par contenant) d'après
la liste « Codes vinicoles GAMMA/DAE » des produits du Roussillon et les « Codes vinicoles interprofessionnels 2026 ». Ne remplit que les cases vides ;
les écarts avec une valeur déjà présente sont seulement signalés.
Ajoute aussi à la BDD complète les produits de la liste absents de la base INAO.
Usage : python3 dae_roussillon.py entree.xlsx sortie.xlsx"""
import sys
from openpyxl import load_workbook

W, I = 'W200', 'I000'
# famille : (catégorie accise, NC8 <2L, 2-10L, >10L, interpro <2L, 2-10L, >10L)
FAMILLES = {
    'collioure_b': (W, '22042138', '22042227', '22042927', '5734', '8734', '8734'),
    'cdr_b': (W, '22042138', '22042227', '22042927', '5739', '8739', '8739'),
    'igp_b': (W, '22042179', '22042279', '22042979', '5852', '5852', '5852'),
    'maury_sec': (W, '22042147', '22042227', '22042927', '8733', '8733', '8733'),
    'collioure_rr': (W, '22042147', '22042227', '22042927', '8735', '8735', '8735'),
    'crv': (W, '22042147', '22042227', '22042927', '8736', '8736', '8736'),
    'cdr_r': (W, '22042147', '22042227', '22042927', '8737', '8737', '8737'),
    'cdr_s': (W, '22042147', '22042227', '22042927', '8738', '8738', '8738'),
    'igp_rr': (W, '22042180', '22042280', '22042980', '5852', '5852', '5852'),
    'muscat': (I, '22042190', '22042290', '22042990', '1010', '1010', '1010'),
    'banyuls': (I, '22042190', '22042290', '22042990', '2011', '2011', '2011'),
    'maury_doux': (I, '22042190', '22042290', '22042990', '2019', '2019', '2019'),
    'rivesaltes': (I, '22042190', '22042290', '22042990', '3012', '3012', '3012'),
    'rancio_igp': (W, '22042190', '22042290', '22042990', 'Aucun', 'Aucun', 'Aucun'),
    'autres_vdn': (I, '22042190', '22042290', '22042990', '8031', '8031', '8031'),
}
# IGP Pays d'Oc tranquille, codes interpro par cépage (codes vinicoles interprofessionnels 2026)
OC_BLANC = [('chardonnay', '3843'), ('sauvignon', '3844'), ('viognier', '3947'), ('grenache', '3948'), ('terret', '3949'),
            ('muscat', '3950'), ('chenin', '3951'), ('marsanne', '3952'), ('vermentino', '3953'), ('chasan', '3954'),
            ('macabeu', '3955'), ('mauzac', '3956'), ('colombard', '3957'), ('roussanne', '3958')]
OC_ROUGE = [('merlot', '3832'), ('syrah', '3833'), ('cabernet-sauvignon', '3834'), ('cabernet sauvignon', '3834'), ('grenache', '3835'),
            ('cabernet franc', '3929'), ('pinot noir', '3930'), ('marselan', '3931'), ('petit verdot', '3932'), ('cot', '3933'),
            ('malbec', '3933'), ('mourvèdre', '3934'), ('portan', '3935'), ('cinsaut', '3936'), ('cinsault', '3936')]
OC_ROSE = [('cinsault', '3838'), ('cinsaut', '3838'), ('syrah', '3840'), ('merlot', '3938'), ('cabernet-sauvignon', '3939'),
           ('cabernet sauvignon', '3939'), ('cabernet franc', '3940'), ('pinot', '3942'), ('marselan', '3943'), ('cot', '3944'),
           ('malbec', '3944'), ('muscat', '3945')]


def pays_doc(coul, cepage):
    """Codes d'un Pays d'Oc tranquille ; interpro vide quand la liste ne permet pas de trancher"""
    c = (cepage or 'N/A').lower()
    blanc = coul == 'Blanc'
    nc = ('22042179', '22042279', '22042979') if blanc else ('22042180', '22042280', '22042980')
    if c.startswith('multi'):
        ip = None  # bi-cépage, tri-cépage ou autres : à préciser
    elif c == 'n/a':
        ip = {'Blanc': '3959', 'Rouge': '3937', 'Rosé': '3946'}[coul]
    elif coul == 'Rosé' and c.startswith('grenache'):
        ip = None  # deux codes dans la liste 2026 (3839 et 3941)
    else:
        table = OC_BLANC if blanc else OC_ROUGE if coul == 'Rouge' else OC_ROSE
        ip = next((v for k, v in table if c.startswith(k)), {'Blanc': '3959', 'Rouge': '3937', 'Rosé': '3946'}[coul])
    return (W, *nc, ip, ip, ip)
AJOUTS = [
    ('1R175NRA', 'AOP', 'Banyuls', 'Roussillon', 'Banyuls rancio', 'Rouge', 'N/A', 'Vin doux naturel', '66'),
    ('1B180N50', 'AOP', 'Maury', 'Roussillon', 'Vin apte Maury blanc ou ambré', 'Ambré', 'N/A', 'Vin doux naturel', '66'),
]


def famille(code, siqo, app, coul, typ):
    tranquille = typ == 'Vin tranquille'
    if siqo == 'AOP':
        if app == 'Collioure':
            return 'collioure_b' if coul == 'Blanc' else 'collioure_rr'
        if app.startswith('Côtes du Roussillon Villages'):
            return 'crv'
        if app.startswith('Côtes du Roussillon'):
            return {'Blanc': 'cdr_b', 'Rouge': 'cdr_r', 'Rosé': 'cdr_s'}.get(coul)
        if app == 'Maury':
            return 'maury_sec' if tranquille else 'maury_doux'
        if app == 'Muscat de Rivesaltes':
            return 'muscat'
        if app.startswith('Banyuls'):
            return 'banyuls'
        if app == 'Rivesaltes':
            return 'rivesaltes'
        if app == 'Grand Roussillon' and typ == 'Vin doux naturel':
            return 'autres_vdn'
    if siqo == 'IGP' and app in ('Côtes Catalanes', 'Côte Vermeille') and tranquille:
        if code[5:6] == 'L':
            return 'rancio_igp'
        return 'igp_b' if coul == 'Blanc' else 'igp_rr'
    return None


def main(entree, sortie):
    wb = load_workbook(entree)
    bdd = wb['BDD complète']
    h = [c.value for c in bdd[1]]
    codes = {r[0] for r in bdd.iter_rows(min_row=2, values_only=True)}
    for a in AJOUTS:
        if a[0] not in codes:
            bdd.append(list(a)[: len(h)])
    B = {r[0]: r for r in bdd.iter_rows(min_row=2, values_only=True)}
    K = {k: i for i, k in enumerate(h)}
    ws = wb['Roussillon']
    hr = [c.value for c in ws[1]]
    if 'categorie_accise' not in hr:
        ws.cell(1, len(hr) + 1, 'categorie_accise')
        hr.append('categorie_accise')
    J = {k: i + 1 for i, k in enumerate(hr)}
    cols = ['categorie_accise', 'nc8_moins_2l', 'nc8_2_10l', 'nc8_plus_10l', 'interpro_moins_2l', 'interpro_2_10l', 'interpro_plus_10l']
    remplies, ecarts, sans, aPreciser = 0, [], [], []
    for r in range(2, ws.max_row + 1):
        code = ws.cell(r, J['code_inao']).value
        b = B.get(code)
        if not b:
            continue
        f = famille(str(code), b[K['siqo']], b[K['appellation']] or '', b[K['couleur']], b[K['type']])
        if f:
            valeurs = FAMILLES[f]
        elif b[K['siqo']] == 'IGP' and b[K['appellation']] == "Pays d'Oc" and b[K['type']] == 'Vin tranquille':
            valeurs = pays_doc(b[K['couleur']], b[K['cepage']])
            if valeurs[4] is None:
                aPreciser.append(code)
        else:
            sans.append(code)
            continue
        for col, val in zip(cols, valeurs):
            if val is None:
                continue
            c = ws.cell(r, J[col])
            # Maury doux : 2019 dans la liste 2026 (depuis 2022), 8000 est l'ancien code générique « Roussillon »
            if f == 'maury_doux' and col.startswith('interpro') and str(c.value) == '8000':
                c.value = val
                remplies += 1
                continue
            if c.value in (None, ''):
                c.value = val
                remplies += 1
            elif str(c.value).strip() != val:
                ecarts.append((code, col, c.value, val))
    wb.save(sortie)
    print('cases remplies', remplies, '; écarts', len(ecarts), '; lignes hors liste', len(sans), '; interpro à préciser', len(aPreciser))
    for e in ecarts[:40]:
        print('  écart', e)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
