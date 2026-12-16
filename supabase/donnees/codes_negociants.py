"""Codes produits négociants (liste officielle « produits déclarables pour les négociants ») :
seuls les vins tranquilles, mousseux et VCI en ont un. Remplit les cases vides des feuilles de pack
et signale les valeurs existantes qui ne suivent pas la liste.
Usage : python3 codes_negociants.py entree.xlsx sortie.xlsx"""
import sys
from openpyxl import load_workbook


def code_negociant(code, siqo, typ, cepage):
    code = str(code)
    coul = code[1:2]
    if coul not in ('B', 'R', 'S'):
        return None
    avec_cepage = cepage not in (None, '', 'N/A')
    vci = typ == 'VCI' or code.rstrip().endswith('VC')
    if siqo == 'AOP':
        if vci:
            return f'1{coul}998S VC'
        return {'Vin tranquille': f'1{coul}998S', 'Vin mousseux': f'1{coul}998M'}.get(typ)
    if siqo == 'IGP':
        if vci:
            return f'3{coul}998S VC'
        if typ == 'Vin tranquille':
            return f'3{coul}998SCP' if avec_cepage else f'3{coul}998S'
        if typ == 'Vin mousseux':
            return f'3{coul}998M'
    if siqo == 'VSIG':
        if typ == 'Vin tranquille':
            return f'4{coul}500SCP' if avec_cepage or code[2:5] == '500' else f'4{coul}999S'
        if typ == 'Vin mousseux':
            return f'4{coul}900M'
    return None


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
