import csv, re, collections, unicodedata
D='/home/claude/agrafe/supabase/donnees/'
def sa(s): return unicodedata.normalize('NFD', s).encode('ascii','ignore').decode().lower().strip()
inao=[x for x in csv.DictReader(open(D+'codes_inao_recoltants.csv',encoding='utf-8-sig'))]
SIQO={'1':'AOP','3':'IGP','4':'VSIG'}
COUL={'B':'Blanc','R':'Rouge','S':'Rosé'}
TYPE={'S':'Tranquille',' ':'Tranquille','':'Tranquille','M':'Mousseux','P':'Pétillant','N':'Vin doux naturel','L':'Liquoreux','D':'Vendanges tardives ou SGN','Z':'Vin de liqueur','U':'Surmûris','I':'Passerillé','E':'Base eau-de-vie','H':'Base eau-de-vie','R':'Autre','J':'Jeune vin','B':'Autre'}
def couleur(code, lib):
    l=sa(lib)
    for k,v in (('ambre','Ambré'),('tuile','Tuilé'),('grenat','Grenat')):
        if k in l: return v
    return COUL.get(code[1:2],'')
def negoce(code, lib, siqo, typ):
    if siqo not in ('1','3','4') or code[1:2] not in COUL: return ''
    c=code[1]
    vci = 'vci' in sa(lib).split() or code[6:8]=='99' and sa(lib).startswith('vci')
    m = 'M' if typ in ('Mousseux',) else 'S' if typ=='Tranquille' else None
    if not m: return ''
    if siqo=='1': return f"1{c}998{m}" + (' VC' if vci and m=='S' else '')
    cep = len(code)==8 and code[6:8].strip()!='' 
    if siqo=='3':
        if vci and m=='S': return f"3{c}998S VC"
        return f"3{c}998{m}" + ('CP' if cep and m=='S' else '')
    if siqo=='4':
        if m=='M': return f"4{c}900M"
        return f"4{c}500SCP" if cep else f"4{c}999S"
neg={x['code_produit'] for x in csv.DictReader(open(D+'codes_negoce.csv',encoding='utf-8-sig'))}
# base 3 aplatie + base 4 aplatie (pont nom -> code INAO)
dae=list(csv.DictReader(open(D+'a_importer/codes_dae.csv',encoding='utf-8'),delimiter=';'))
rec=list(csv.DictReader(open(D+'a_importer/codes_recolte.csv',encoding='utf-8'),delimiter=';'))
pont={}
for x in rec: pont[(sa(x['Appellation']), sa(x['Couleur']))]=x['Code INAO']
CONT={'Moins de 2 L':'Moins de 2 L','2 à 10 L':'2 à 10 L','Plus de 10 L':'Plus de 10 L'}
# Correspondance base 3 (noms groupés du Roussillon) -> préfixes INAO (5 caractères) et types
T=('Tranquille',); V=('Vin doux naturel',)
R={('banyuls, banyuls grand cru',''):[('1B175',V),('1R175',V),('1S175',V)],
 ('collioure','blanc'):[('1B489',T)],('collioure','rose'):[('1S489',T)],('collioure','rouge'):[('1R489',T)],
 ('cotes catalanes et cote vermeille','blanc'):[('3B661',T),('3B665',T)],
 ('cotes catalanes et cote vermeille','rose'):[('3S661',T),('3S665',T)],
 ('cotes catalanes et cote vermeille','rouge'):[('3R661',T),('3R665',T)],
 ('cotes de roussillon','blanc'):[('1B480',T)],('cotes du roussillon','rose'):[('1S480',T)],('cotes du roussillon','rouge'):[('1R480',T)],
 ('cotes du roussillon villages et crv communales','rouge'):[('1R481',T),('1R485',T)],
 ('cotes du roussillon villages et crv communales','rose'):[('1S481',T),('1S485',T)],
 ('igp rancio sec (cotes catalanes & cote vermeille) > 15deg',''):[('3B664',('Liquoreux',)),('3R664',('Liquoreux',)),('3S664',('Liquoreux',))],
 ('maury doux',''):[('1B180',V),('1R180',V),('1S180',V)],
 ('maury sec','rouge'):[('1R180',T)],('maury sec','rose'):[('1S180',T)],
 ('muscat de rivesaltes',''):[('1B184',V)],
 ('rivesaltes',''):[('1B188',V),('1R188',V),('1S188',V)]}
nc={}  # (prefixe5, type) -> contenant -> (nc8, interpro)
non_relie=set()
for x in dae:
    k=(sa(x['Appellation']).replace('°','deg'), sa(x['Couleur']))
    k=(k[0].replace(' 15',' 15deg') if '>' in k[0] and 'deg' not in k[0] else k[0], k[1])
    if k not in R: non_relie.add(k); continue
    for p,types in R[k]:
        for t in types: nc.setdefault((p,t),{})[x['Contenant']]=(x['Code douane'],x['Code interpro'])
lignes=[]; stats=collections.Counter()
for x in inao:
    code=x['code_inao'].strip(); lib=x['libelle'].strip()
    s=code[0]; siqo=SIQO.get(s,'')
    typ=TYPE.get(code[5:6] if len(code)>5 else '', 'Autre')
    coul=couleur(code,lib)
    ng=negoce(code,lib,s,typ)
    if ng and ng not in neg: stats['negoce_inconnu']+=1; ng=''
    for cont in CONT:
        n8,ip=nc.get((code[:5],typ),{}).get(cont,('',''))
        lignes.append([code,siqo,ng,lib,coul,typ,cont,n8,ip])
    stats['codes']+=1
    if ng: stats['avec_negoce']+=1
    if (code[:5],typ) in nc: stats['avec_nc8']+=1
w=csv.writer(open('/tmp/ref/referentiel_viticole.csv','w',encoding='utf-8',newline=''),delimiter=';')
E=['Code INAO','SIQO','Code négociant stock','Appellation','Couleur','Type','Contenant','Code NC8','Code interpro']
w.writerow(E); w.writerows(lignes)
w=csv.writer(open('/tmp/ref/referentiel_roussillon.csv','w',encoding='utf-8',newline=''),delimiter=';'); w.writerow(E)
w.writerows([l for l in lignes if l[0][2:5] in {'175','180','184','188','480','481','485','489','661','664','665'}])
print(stats, 'lignes', len(lignes)); print('non reliés base3', sorted(non_relie))
# contrôle base 4 contre base 1
b1={x['code_inao'].strip():x['libelle'] for x in inao}
manq=[(x['Code INAO'],x['Libellé']) for x in rec if x['Code INAO'] not in b1]
print('base4 absents de base1', len(manq), manq[:15])
