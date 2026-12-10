# Construit le référentiel viticole : une ligne par code INAO.
# Tout vient des fichiers fournis : base 1 (codes INAO), base 2 (codes négociants), base 3 (NC8, Roussillon).
import csv, re, collections, unicodedata, sys
exec(open(__file__.replace('construire_referentiel.py','regles_referentiel.py')).read().split("lignes=[]; stats")[0])  # reprend lecture, règles NC8
negoce_lib={x['code_produit']:x['libelle'] for x in csv.DictReader(open(D+'codes_negoce.csv',encoding='utf-8-sig'))}
def type_neg(ng):
    l=negoce_lib.get(ng,'').lower()
    return 'Vin mousseux' if 'mousseux' in l else 'Vin tranquille' if 'tranquille' in l else ''
# Nom d'appellation : début commun des libellés du même groupe (SIQO + numéro)
groupes=collections.defaultdict(list)
for x in inao:
    c=x['code_inao'].strip()
    if len(c)>=5 and c[0] in SIQO: groupes[c[0]+c[2:5]].append(x['libelle'].strip())
MOTS_COUL={'blanc','rouge','rose','rosé','ambre','ambré','tuile','tuilé','grenat','sec','doux'}
def nom_groupe(libs):
    propres=[l for l in libs if not re.match(r'(?i)^(vin |vci|va )',l)] or libs
    mots=[l.split() for l in propres]
    commun=[]
    for t in zip(*mots):
        if len({sa(m) for m in t})==1: commun.append(t[0])
        else: break
    while commun and sa(commun[-1]) in MOTS_COUL: commun.pop()
    if commun: return ' '.join(commun)
    # sinon : le premier mot le plus fréquent du groupe
    return collections.Counter(m[0] for m in mots if m).most_common(1)[0][0]
noms={g:nom_groupe(l) for g,l in groupes.items()}
E=['code_inao','siqo','appellation','libelle','couleur','type','code_negociant','nc8_moins_2l','nc8_2_10l','nc8_plus_10l']
out=[]
for x in inao:
    code=x['code_inao'].strip(); lib=x['libelle'].strip(); s=code[0]
    siqo=SIQO.get(s,'')
    typ6=TYPE.get(code[5:6] if len(code)>5 else '', 'Autre')
    ng=negoce(code,lib,s,typ6)
    if ng not in negoce_lib: ng=''
    nc8=[nc.get((code[:5],typ6),{}).get(k,('',''))[0] for k in ('Moins de 2 L','2 à 10 L','Plus de 10 L')]
    out.append([code,siqo,('VSIG' if siqo=='VSIG' else noms.get(s+code[2:5],lib)) if siqo else lib,lib,couleur(code,lib) if siqo else '',type_neg(ng),ng,*nc8])
w=csv.writer(open('/tmp/ref/referentiel_viticole.csv','w',encoding='utf-8',newline=''))
w.writerow(E); w.writerows(out)
print(len(out))
for c in ['1B489S','1R180N','1R180S','1B001S06','3B661 53','3R661','1R188N02','4B500 01']:
    print([o for o in out if o[0]==c])
print(collections.Counter(o[2] for o in out if o[0].startswith('1')).most_common(5))
