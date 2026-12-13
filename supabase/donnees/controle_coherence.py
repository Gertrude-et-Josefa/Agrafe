import openpyxl,collections,re,unicodedata,sys
def norm(s): return re.sub(r'[^a-z0-9]+',' ',unicodedata.normalize('NFD',str(s or '')).encode('ascii','ignore').decode().lower()).strip()
src=open('/home/claude/agrafe/supabase/donnees/ajouter_interpro.py').read().split("# ---------------------------------------------------------------- correspondance")[0]
src=src.replace("entree, gamma_xlsx, sortie, rapport = sys.argv[1:5]","gamma_xlsx='/mnt/user-data/uploads/3f6856b1-Codes_vinicoles_interprofessionnels_2026.xls'")
src=src.replace("bdd_xlsx = sys.argv[5] if len(sys.argv) > 5 else None","")
exec(src)
GAMMA_CODE={(g['tranche'],g['nc'],g['code']) for g in gamma}
NC_INFO=collections.defaultdict(lambda:{'siqo':set(),'coul':set(),'mous':set()})
for g in gamma:
    i=NC_INFO[g['nc']]; i['siqo']|=g['siqo']; i['mous'].add(g['mousseux'])
    i['coul']|= (g['coul_section'] or {'Blanc','Rouge','Rosé'})
R=list(openpyxl.load_workbook(sys.argv[1],read_only=True).worksheets[0].iter_rows(values_only=True)); h=R[0]
D=[dict(zip(h,['' if v is None else str(v).strip() for v in r])) for r in R[1:]]
out=[]
def pb(d,cols,texte,gravite='À vérifier'): out.append([d['code_inao'],d['siqo'],d['libelle'],cols,texte,gravite])
LET={'B':'Blanc','R':'Rouge','S':'Rosé'}
SIQ={'1':'AOP','3':'IGP','4':'VSIG'}
MOTS={'blanc':'Blanc','rouge':'Rouge','rose':'Rosé','bl':'Blanc'}
TR=['moins_2l','2_10l','plus_10l']; PREF={'moins_2l':'220421','2_10l':'220422','plus_10l':'220429'}
# doublons
cc=collections.Counter(d['code_inao'] for d in D)
for d in D:
    if cc[d['code_inao']]>1: pb(d,'code_inao','Code INAO en double','Erreur')
lc=collections.defaultdict(list)
for d in D: lc[norm(d['libelle'])].append(d['code_inao'])
for d in D:
    if len(lc[norm(d['libelle'])])>1: pb(d,'libelle',f"Même libellé que {', '.join(c for c in lc[norm(d['libelle'])] if c!=d['code_inao'])}")
suf=collections.defaultdict(collections.Counter)
for d in D:
    c=d['code_inao']
    if d['siqo'] in ('IGP','VSIG') and len(c)==8 and c[6:8].strip(): suf[c[6:8]][d['cepage']]+=1
for d in D:
    c=d['code_inao']; s=d['siqo']; lib=d['libelle']; nl=norm(lib); typ=d['type']
    if not s: continue  # lies, rebêches… hors référentiel produit
    # 1. code / SIQO
    if SIQ.get(c[0])!=s: pb(d,'code_inao / siqo',f"Le code commence par {c[0]} ({SIQ.get(c[0],'?')}) mais la SIQO est {s}",'Erreur')
    # 2. code / couleur
    lc_=LET.get(c[1])
    if d['couleur'] in ('Blanc','Rouge','Rosé') and lc_ and lc_!=d['couleur']: pb(d,'code_inao / couleur',f"La 2e lettre du code ({c[1]}) donne {lc_}, la couleur est {d['couleur']}",'Erreur')
    if not d['couleur']: pb(d,'couleur','Couleur vide')
    # 3. libellé / couleur (premier mot de couleur)
    nl_c=nl
    for w_ in norm(d['cepage']).split(): nl_c=re.sub(r'\b'+w_+r'\b','',nl_c)
    m=[MOTS[x] for x in nl_c.split() if x in MOTS]
    if m and d['couleur'] in ('Blanc','Rouge','Rosé') and m[0]!=d['couleur']: pb(d,'libelle / couleur',f"Le libellé dit {m[0]}, la couleur est {d['couleur']}")
    # 4. appellation / libellé
    a=norm(d['appellation'])
    if s!='VSIG' and a and a not in nl and a.replace(' ','') not in nl.replace(' ',''):
        if not all(t in nl for t in a.split() if len(t)>3): pb(d,'appellation / libelle',f"L'appellation « {d['appellation']} » n'apparaît pas dans le libellé")
    # 5. type / code / libellé
    k=c[5] if len(c)>5 else ''
    if not typ: pb(d,'type','Type vide')
    if k=='M' and typ not in ('Vin mousseux','VCI'): pb(d,'code_inao / type',f"Code en M (mousseux) mais type « {typ or 'vide'} »",'Erreur')
    if k=='U' and typ!='Vin de raisins surmûris': pb(d,'code_inao / type',f"Code en U (surmûris) mais type « {typ or 'vide'} »",'Erreur')
    if k=='P' and typ!='Vin pétillant': pb(d,'code_inao / type',f"Code en P (pétillant) mais type « {typ or 'vide'} »")
    if typ=='Vin mousseux' and k!='M' and not re.search(r'mousseux|cremant|methode|petillant|effervescent',nl): pb(d,'type / libelle',"Type mousseux sans mousseux ni crémant dans le libellé")
    if re.search(r'\bvin mousseux|\bcremant',nl) and typ not in ('Vin mousseux','VCI'): pb(d,'type / libelle',f"Le libellé parle de mousseux ou crémant, le type est « {typ or 'vide'} »")
    if re.search(r'\bvci\b',nl) and typ!='VCI': pb(d,'type / libelle',f"Le libellé dit VCI, le type est « {typ or 'vide'} »")
    if typ=='VCI' and not re.search(r'\bvci\b',nl): pb(d,'type / libelle',"Type VCI sans VCI dans le libellé")
    if 'surmuris' in nl and typ!='Vin de raisins surmûris': pb(d,'type / libelle',f"Le libellé dit surmûris, le type est « {typ or 'vide'} »")
    # 6. code négociant
    n_=d['code_negociant']
    if n_:
        if n_[:2]!=c[:2]: pb(d,'code_negociant / code_inao',f"Code négociant {n_} : ne commence pas comme le code ({c[:2]})",'Erreur')
        if ('M' in n_[5:6])!=(typ=='Vin mousseux' or k=='M'): pb(d,'code_negociant / type',f"Code négociant {n_} et type « {typ} » ne concordent pas (M = mousseux)")
        if ('VC' in n_)!=(typ=='VCI') and s=='AOP' and not (typ=='VCI' and k=='M'): pb(d,'code_negociant / type',f"Code négociant {n_} et type « {typ} » ne concordent pas (VC = VCI)")
    # 7. NC8 / tranche / type / couleur / siqo
    ncs={t:d[f'nc8_{t}'] for t in TR}
    for t,nc in ncs.items():
        if not nc: continue
        if not re.fullmatch(r'\d{8}',nc): pb(d,f'nc8_{t}',f"NC8 « {nc} » mal formé",'Erreur'); continue
        mous = nc.startswith('220410')
        if not mous and not nc.startswith(PREF[t]): pb(d,f'nc8_{t}',f"NC8 {nc} ne correspond pas au contenant ({PREF[t]}…)",'Erreur')
        if mous and typ not in ('Vin mousseux','VCI','Vin pétillant'): pb(d,f'nc8_{t} / type',f"NC8 {nc} (mousseux) mais type « {typ} »",'Erreur')
        if not mous and typ=='Vin mousseux': pb(d,f'nc8_{t} / type',f"Type mousseux mais NC8 {nc} de vin tranquille",'Erreur')
        i=NC_INFO.get(nc)
        if i is None: pb(d,f'nc8_{t}',f"NC8 {nc} absent du fichier des codes interpro")
        else:
            if s not in i['siqo']: pb(d,f'nc8_{t} / siqo',f"NC8 {nc} est un code {'/'.join(sorted(i['siqo']))}, la ligne est {s}",'Erreur')
            if d['couleur'] in ('Blanc','Rouge','Rosé') and d['couleur'] not in i['coul']: pb(d,f'nc8_{t} / couleur',f"NC8 {nc} est un code {'/'.join(sorted(i['coul']))}, la ligne est {d['couleur']}",'Erreur')
    v=[x for x in ncs.values() if x and not x.startswith('220410')]
    if 0<sum(1 for x in ncs.values() if x)<3: pb(d,'nc8',"NC8 rempli pour une partie des contenants seulement")
    # 8. interpro / NC8
    for t in TR:
        ip=d[f'interpro_{t}']; nc=ncs[t]
        if ip and not nc: pb(d,f'interpro_{t} / nc8_{t}',f"Code interpro {ip} sans NC8",'Erreur')
        if ip and nc and (t,nc,ip) not in GAMMA_CODE: pb(d,f'interpro_{t} / nc8_{t}',f"Le code interpro {ip} n'existe pas avec le NC8 {nc} pour ce contenant",'Erreur')
        if nc and not ip: pb(d,f'interpro_{t}',f"NC8 {nc} sans code interpro")
    # 9. cépage
    cep=d['cepage']
    if not cep: pb(d,'cepage','Cépage vide')
    if s in ('IGP','VSIG') and len(c)==8 and c[6:8].strip():
        if cep=='N/A': pb(d,'cepage / code_inao',f"Suffixe {c[6:8]} mais cépage N/A")
        if len(suf[c[6:8]])>1:
            pb(d,'cepage / code_inao',f"Le suffixe {c[6:8]} donne plusieurs cépages : {', '.join(f'{k} ({v})' for k,v in suf[c[6:8]].most_common())}")
    if cep not in ('','N/A','Multi CPG'):
        lettre=nl.split()[-1] if nl.split() and not re.search(r'pts\.?g$|pt\.?g$',lib.lower()) else ''
        coul_cep=cep.split()[-1].lower()
        attendu={'b':'blanc','n':'noir','g':'gris','rs':'rose'}.get(lettre)
        if attendu and coul_cep in ('blanc','noir','gris','rose','rouge') and attendu!=coul_cep and not (attendu=='noir' and coul_cep=='rouge'):
            pb(d,'cepage / libelle',f"Le libellé finit par « {lettre.upper()} » ({attendu}), le cépage est « {cep} »")
w=openpyxl.Workbook(); ws=w.active; ws.title='Incohérences'
ws.append(['Code INAO','SIQO','Libellé','Colonnes','Incohérence','Gravité'])
for x in sorted(out,key=lambda x:(x[5]!='Erreur',x[3],x[0])): ws.append(x)
ws.freeze_panes='A2'; ws.auto_filter.ref=ws.dimensions
for col,wd in zip('ABCDEF',[11,6,55,28,80,11]): ws.column_dimensions[col].width=wd
r2=w.create_sheet('Synthèse'); r2.append(['Colonnes','Incohérence (type)','Gravité','Lignes'])
syn=collections.Counter((x[3],re.sub(r'Même libellé que .*','Même libellé qu’un autre code',re.sub(r'«[^»]*»|\d{4,}|[A-Z0-9]{2}(?= mais| donne)|\([^)]*\)','…',x[4])),x[5]) for x in out)
for (a,b,g),n in sorted(syn.items(),key=lambda kv:(kv[0][2]!='Erreur',-kv[1])): r2.append([a,b,g,n])
for col,wd in zip('ABCD',[28,90,11,8]): r2.column_dimensions[col].width=wd
w.save('/home/claude/livraison/referentiel_incoherences.xlsx')
for (a,b,g),n in sorted(syn.items(),key=lambda kv:(kv[0][2]!='Erreur',-kv[1])): print(n,g,a,'|',b)
print('total',len(out),'lignes touchées',len({x[0] for x in out}))
