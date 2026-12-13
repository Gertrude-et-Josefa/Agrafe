import csv, json, re, collections
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
L=list(csv.DictReader(open('ref_out.csv')))
choix=json.load(open('choix.json'))
# corrections et propositions données dans le chat
PROPOS={'00':'N/A','23':'Ravat blanc','58':"Pineau d'Aunis",'59':'Pinot blanc','62':'Portugais bleu','66':'Rose du Var','AK':'Terret blanc',
        'EI':'Rivairenc blanc','EJ':'Rivairenc gris','EX':'Velteliner rouge précoce','EY':'Muscat à petits grains roses','FU':'Bouteillan blanc',
        'GC':'Franc noir de Haute-Saône','GF':'Plant de Brunel','CN':'Gamay de Bouze','92':'Trousseau gris','60':'Piquepoul gris','AL':'Terret gris'}
QUESTION={'00':'54','23':'55','58':'56','59':'57','62':'58','66':'59','AK':'60','EI':'61','EJ':'62','EX':'63','EY':'64','FU':'65','GC':'66','GF':'67'}
rap={}
for r in csv.reader(open('rapport.csv'),delimiter=';'):
    if r[3]!='retenu' and r[0]!='Code INAO': rap.setdefault(r[0],[]).append(r)
controles=[]
# second fichier (version 11 colonnes) : types plus précis (VCI, vin pétillant) et cépages à recouper
AUTRE={}
# type de vin par appellation d'après la base interprofessionnelle (quand il est unique)
TYPE_BDD={}
try:
    _t=collections.defaultdict(set)
    for r in list(__import__('openpyxl').load_workbook('/tmp/bdd/bdd.xlsx',read_only=True).worksheets[0].iter_rows(values_only=True))[1:]:
        if r[0] and r[1]: _t[re.sub(r'[^a-z0-9]+',' ',__import__('unicodedata').normalize('NFD',r[0]).encode('ascii','ignore').decode().lower()).strip()].add(r[1])
    CONV={'Vin Doux Naturel':'Vin doux naturel','Vin de liqueur':'Vin de liqueur','Vin Tranquille':'Vin tranquille','Vin Effervescent':'Vin mousseux'}
    TYPE_BDD={k:CONV.get(next(iter(v))) for k,v in _t.items() if len(v)==1}
except FileNotFoundError: pass
try:
    for r in list(__import__('openpyxl').load_workbook('/tmp/dl/autre_version.xlsx',read_only=True).worksheets[0].iter_rows(values_only=True))[1:]:
        AUTRE[r[0]]={'type':r[6],'cepage':r[5]}
except FileNotFoundError: pass
import openpyxl as _ox
DECIS={}
try:
    _w=_ox.load_workbook('/tmp/dl/decisions.xlsx',read_only=True)
    for r in list(_w['Contrôle'].iter_rows(values_only=True))[1:]:
        if r[6] not in (None,''): DECIS[(r[0],r[3],r[5])]=str(r[6]).strip()
except FileNotFoundError: pass
COUL_CEP={r['cepage']:r['couleur_baie'] for r in csv.DictReader(open('/home/claude/agrafe/supabase/donnees/cepages_de_cuve.csv',encoding='utf-8'))}
COUL_CEP['Muscat']=''
LETTRE={'B':'Blanc','R':'Rouge','S':'Rosé'}
MOTS_C={'blanc':'Blanc','bl':'Blanc','rouge':'Rouge','rg':'Rouge','rose':'Rosé','rs':'Rosé'}
def _n(t): return re.sub(r'[^a-z0-9]+',' ',__import__('unicodedata').normalize('NFD',t or '').encode('ascii','ignore').decode().lower()).split()
MOT_BAIE={'Noire':'noir','Blanche':'blanc','Grise':'gris','Rose':'rose','Rouge':'rouge'}
LETTRE_BAIE={'n':'noir','b':'blanc','g':'gris','rs':'rose','r':'rouge'}
def avec_couleur(cep, lib):
    """« Goldriesling » + lettre B du libellé → « Goldriesling blanc » ; « Grenache » (noire) → « Grenache noir »"""
    if not cep or cep in ('N/A','Multi CPG') or ',' in cep:
        return cep
    mots=cep.split(' ')
    PLUR={'blancs':'blanc','roses':'rose','rouges':'noir','noirs':'noir','grises':'gris'}
    if mots[-1].lower() in PLUR:
        # « Muscat à petits grains rouges » → « Muscat à petits grains noir » (couleur de la lettre du libellé)
        t=_n(lib); lettre=LETTRE_BAIE.get(t[-1]) if t else None
        return ' '.join(mots[:-1]+[lettre or PLUR[mots[-1].lower()]])
    if mots[-1].lower() in ('noir','blanc','gris','rose','rouge'):
        return cep
    t=_n(lib)
    mot=LETTRE_BAIE.get(t[-1]) if t else None
    mot=mot or MOT_BAIE.get(COUL_CEP.get(cep,''))
    return f'{cep} {mot}' if mot else cep
def couleur_libelle(lib):
    f=[MOTS_C[m] for m in _n(lib) if m in MOTS_C]
    return f[0] if f else ''
def ctl(l,quoi,prop,raison): controles.append([l['code_inao'],l['siqo'],l['libelle'],quoi,prop,raison,DECIS.get((l['code_inao'],quoi,raison),'')])
for l in L:
    c=l['code_inao']; s=c[6:8].strip() if len(c)>=8 else ''
    l['a_controler']=''
    if l['siqo'] in ('IGP','VSIG') and s:
        top,f=choix.get(s,('',"À choisir : non trouvé"))
        if s in PROPOS: top=PROPOS[s]
        cep_lib=l['cepage']
        l['cepage']=top or cep_lib or ''
        if s in QUESTION: ctl(l,'Cépage',l['cepage'],f'Suffixe {s} : choix à valider (question {QUESTION[s]})')
        elif s=='CN': ctl(l,'Cépage',l['cepage'],'Suffixe CN : lecture automatique fausse (Tinta Barroca), corrigée en Gamay de Bouze')
        elif s=='92': ctl(l,'Cépage',l['cepage'],'Suffixe 92 : Trousseau gris (lettre G des libellés sans IG)')
        elif f.startswith('Abrégé'): ctl(l,'Cépage',l['cepage'],f'Suffixe {s} : cépage seulement abrégé dans les libellés, lecture à valider')
        elif f.startswith('Couleur'): ctl(l,'Cépage',l['cepage'],f'Suffixe {s} : couleur donnée par la lettre de fin de libellé')
        elif not l['cepage']: ctl(l,'Cépage','',f'Suffixe {s} : cépage non trouvé')
        if cep_lib and l['cepage'] and cep_lib!=l['cepage'] and cep_lib.split(' ')[0]!=l['cepage'].split(' ')[0]:
            ctl(l,'Cépage',l['cepage'],f'Le libellé indique « {cep_lib} », le suffixe {s} donne « {l["cepage"]} »')
    if not l['cepage']:
        l['cepage']='N/A'
    l['cepage']=avec_couleur(l['cepage'], l['libelle'])
    l['couleur_code']=LETTRE.get(c[1:2],'')
    l['couleur_libelle']=couleur_libelle(l['libelle'])
    _f=l['cepage'].split(' ')[-1].lower()
    l['couleur_cepage']={'noirs':'noir','blancs':'blanc','grises':'gris','roses':'rose','rouges':'rouge'}.get(_f,_f) if _f in ('noir','blanc','gris','rose','rouge','noirs','blancs','grises','roses','rouges') else ''
    if l['couleur_libelle'] and l['couleur_code'] and l['couleur_libelle']!=l['couleur_code']:
        ctl(l,'Couleur',l['couleur_code'],f"Le code (2e lettre « {c[1]} ») donne {l['couleur_code']}, le libellé dit {l['couleur_libelle']}")
    if l['couleur'] and l['couleur_code'] and l['couleur'] in ('Blanc','Rouge','Rosé') and l['couleur']!=l['couleur_code']:
        ctl(l,'Couleur',l['couleur_code'],f"Le code (2e lettre « {c[1]} ») donne {l['couleur_code']}, la colonne couleur dit {l['couleur']}")
    # couleur du vin et couleur du cépage peuvent différer (blanc de noirs…) : pas de contrôle
    # appellation tronquée dans la source (« Côtes » pour le Macvin du Jura…) : reprise du libellé
    for motif,app in ((r'macvin du jura','Macvin du Jura'),(r'bourgogne mousseux','Bourgogne mousseux'),(r'^coteaux de die','Coteaux de Die')):
        if l['siqo']=='AOP' and l['appellation'] in ('Côtes','Coteaux','Clairette') and re.search(motif,l['libelle'].lower()):
            l['appellation']=app
    # type : celui du second fichier quand il est renseigné, sinon ce que dit le libellé
    a=AUTRE.get(c,{})
    if a.get('type'): l['type']=a['type']
    if not l.get('type'):
        lib=l['libelle'].lower()
        if 'surmuri' in lib or 'surmûri' in lib: l['type']='Vin de raisins surmûris'
        elif 'vin de liqueur' in lib: l['type']='Vin de liqueur'
        elif re.search(r'vendanges tardives|grains nobles',lib): l['type']='Vin tranquille'
        elif 'vin doux naturel' in lib: l['type']='Vin doux naturel'
        elif re.search(r'\bvci\b',lib): l['type']='VCI'
        elif 'pétillant' in lib or 'petillant' in lib: l['type']='Vin pétillant'
        elif re.search(r'mousseux|crémant|cremant',lib): l['type']='Vin mousseux'
        elif TYPE_BDD.get(' '.join(_n(l['appellation']))) and l['siqo']=='AOP':
            l['type']=TYPE_BDD[' '.join(_n(l['appellation']))]
        elif l.get('nc8_moins_2l','').startswith('22042') and l['nc8_moins_2l'][-2:] not in ('90','89','91','92','93','94','95','96','97','98','99'):
            # NC8 de vin tranquille de 15° au plus
            l['type']='Vin tranquille'
        else: ctl(l,'Type','','Type non renseigné, rien dans le libellé ne le précise')
    # cépage donné par le second fichier sans suffixe ni cépage dans le libellé
    if a.get('cepage') not in (None,'','N/A') and l['cepage'] in ('N/A',''):
        ctl(l,'Cépage','N/A',f"Le second fichier indique « {a['cepage']} », mais ni le libellé ni le code ne donnent de cépage")
    # VCI : suffixe 9x en AOP <-> VCI dans le libellé
    if l['siqo']=='AOP':
        vci=bool(re.search(r'\bVCI\b',l['libelle'])); neuf=len(c)==8 and c[6]=='9'
        if neuf and not vci: ctl(l,'Mention VCI','',f'Suffixe {c[6:8]} (9x = VCI) mais pas de VCI dans le libellé')
        if vci and not neuf: ctl(l,'Mention VCI','VCI',f'VCI dans le libellé mais suffixe « {c[6:8].strip() or "aucun"} » (attendu 9x)')
    for r in rap.get(c,[]):
        quoi='Code interpro'
        if r[3]=='ambigu': ctl(l,quoi,'',f'Contenant {r[2]} : plusieurs codes possibles : {r[4]}')
        elif r[3]=='regroupement':
            vg,lib_=r[4].split(' : ',1)
            ctl(l,quoi,l.get(f'interpro_{r[2]}',''),f"Contenant {r[2]} : code de regroupement d'après le vignoble ({vg.replace('AOP ','').title()}) : {lib_}")
        else: ctl(l,quoi,'',r[4].capitalize()+' : code de mention à vérifier')
for x in controles:
    if x[3]=='Cépage' and x[6]:
        for l in L:
            pass
# un même suffixe = un même cépage : la couleur se lit sur les libellés complets (pas les mousseux et surmûris, tronqués)
maj=collections.defaultdict(collections.Counter)
for l in L:
    c_=l['code_inao']
    if l['siqo'] in ('IGP','VSIG') and len(c_)==8 and c_[6:8].strip() and not re.search(r'MOUSSEUX|SURMURIS',l['libelle'],re.I):
        maj[c_[6:8]][l['cepage']]+=1
for l in L:
    c_=l['code_inao']
    if l['siqo'] in ('IGP','VSIG') and len(c_)==8 and maj.get(c_[6:8]):
        l['cepage']=maj[c_[6:8]].most_common(1)[0][0]
dec_cep={}
for x in controles:
    if x[3]=='Cépage' and x[6]:
        dec_cep[x[0]]=x[6].strip()
for l in L:
    if l['code_inao'] in dec_cep:
        l['cepage']=dec_cep[l['code_inao']]
        fin=l['cepage'].split(' ')[-1].lower()
        l['couleur_cepage']=fin if fin in ('noir','blanc','gris','rose','rouge') else ''
codes_ctl={x[0] for x in controles}
for l in L: l['a_controler']='Oui' if l['code_inao'] in codes_ctl else ''

wb=Workbook()
ws=wb.active; ws.title='Référentiel'
cols=['code_inao','siqo','appellation','libelle','couleur','couleur_code','couleur_libelle','cepage','type','code_negociant','nc8_moins_2l','nc8_2_10l','nc8_plus_10l','interpro_moins_2l','interpro_2_10l','interpro_plus_10l','a_controler']
ws.append(cols)
for l in L: ws.append([l.get(k,'') for k in cols])
ws.freeze_panes='A2'; ws.auto_filter.ref=ws.dimensions
for cell in ws[1]: cell.font=Font(bold=True)
for col,w in zip('ABCDEFGHIJKLMNOPQ',[11,6,28,48,9,9,9,26,14,14,12,12,12,10,10,10,10]): ws.column_dimensions[col].width=w
wc=wb.create_sheet('Contrôle')
wc.append(['Code INAO','SIQO','Libellé','À contrôler','Valeur proposée','Raison','Décision','Couleur (code)','Couleur (libellé)','Cépage'])
par={l['code_inao']:l for l in L}
controles=[x+[par[x[0]]['couleur_code'],par[x[0]]['couleur_libelle'],par[x[0]]['cepage']] for x in controles]
for x in sorted(controles,key=lambda x:(x[3],x[5],x[0])): wc.append(x)
wc.freeze_panes='A2'; wc.auto_filter.ref=wc.dimensions
for cell in wc[1]: cell.font=Font(bold=True)
for col,w in zip('ABCDEFGHIJ',[11,6,50,15,26,70,18,10,10,26]): wc.column_dimensions[col].width=w
jaune=PatternFill('solid',fgColor='FFF4C2')
for row in wc.iter_rows(min_row=2,min_col=7,max_col=7):
    for cell in row: cell.fill=jaune
wb.save('/home/claude/livraison/referentiel_viticole.xlsx')
print('lignes',len(L),'contrôles',len(controles),collections.Counter(x[3] for x in controles))
print(collections.Counter(l['cepage']=='N/A' for l in L))
