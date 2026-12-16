"""Codes produits négociants (liste officielle « produits déclarables pour les négociants »), un pour chaque produit,
déduit du code INAO. Remplit les cases vides des feuilles de pack
et signale les valeurs existantes qui ne suivent pas la liste.
Usage : python3 codes_negociants.py entree.xlsx sortie.xlsx"""
import sys
from openpyxl import load_workbook


def code_negociant(code, siqo, typ, cepage):
    """Déduit du code INAO seul : catégorie (1er caractère), couleur (2e), M si le code est d'un mousseux,
    VC pour le VCI, CP pour une IGP ou un VSIG avec cépage. Le type de produit (VDN, surmûris…) n'entre pas en compte."""
    code = str(code)
    cat, coul = code[:1], code[1:2]
    if coul not in ('B', 'R', 'S') or cat not in ('1', '3', '4'):
        return None
    mousseux = code[5:6] == 'M'
    vci = code.rstrip().endswith('VC') or typ == 'VCI'
    avec_cepage = cepage not in (None, '', 'N/A')
    if cat == '1':
        return f'1{coul}998M' if mousseux else f'1{coul}998S VC' if vci else f'1{coul}998S'
    if cat == '3':
        if mousseux:
            return f'3{coul}998M'
        if vci:
            return f'3{coul}998S VC'
        return f'3{coul}998SCP' if avec_cepage else f'3{coul}998S'
    if mousseux:
        return f'4{coul}900M'
    return f'4{coul}500SCP' if avec_cepage or code[2:5] == '500' else f'4{coul}999S'


def main(entree, sortie):
    wb = load_workbook(entree)
    h = [c.value for c in wb['BDD complète'][1]]
    K = {k: i for i, k in enumerate(h)}
    B = {r[0]: r for r in wb['BDD complète'].iter_rows(min_row=2, values_only=True)}
    for ws in wb.worksheets[1:]:
        hh = [c.value for c in ws[1]]
        if 'code_negociant' not in hh:
            continue
        j = hh.index('code_negociant') + 1
        remplis, ecarts, vides = 0, [], 0
        for r in range(2, ws.max_row + 1):
            code = ws.cell(r, 1).value
            b = B.get(code)
            if not b:
                continue
            attendu = code_negociant(code, b[K['siqo']], b[K['type']], b[K['cepage']])
            c = ws.cell(r, j)
            if attendu is None:
                if c.value:
                    ecarts.append((code, c.value, None))
                vides += 1
            elif c.value in (None, ''):
                c.value = attendu
                remplis += 1
            elif str(c.value).strip() != attendu:
                ecarts.append((code, c.value, attendu))
        print(ws.title, ': remplis', remplis, '; sans code négociant', vides, '; écarts', len(ecarts), ecarts[:10])
    wb.save(sortie)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
