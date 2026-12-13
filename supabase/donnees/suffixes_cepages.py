import csv, collections, re, unicodedata
def norm(s): return re.sub(r'[^a-z0-9]+',' ',unicodedata.normalize('NFD',s or '').encode('ascii','ignore').decode().lower()).strip()
L=list(csv.DictReader(open('ref_out.csv')))
ceps=[r['cepage'] for r in csv.DictReader(open('/home/claude/agrafe/supabase/donnees/cepages_de_cuve.csv',encoding='utf-8'))]
PET={'a','de','du','d','la','le','les','l'}
def sousseq(ab, mot):
    if not ab or ab[0]!=mot[0]: return False
    it=iter(mot); return all(ch in it for ch in ab)
COUL={'n':'noir','b':'blanc','g':'gris','rs':'rose','r':'rose','gr':'gris'}
MOTS_COUL={'noir','blanc','gris','rose','noirs','blancs','roses','rouges','rouge'}
def abrege(queue, cep):
    """score (>0) si la fin du libellé abrège le cépage ; la lettre finale (N, B, G, RS) doit suivre sa couleur"""
    mots=[m for m in norm(cep).split() if m not in PET]
    couleur=mots[-1] if mots and mots[-1] in MOTS_COUL and len(mots)>1 else None
    if couleur: mots=mots[:-1]
    lettre=None
    if queue and queue[-1] in COUL: lettre=COUL[queue[-1]]; queue=queue[:-1]
    if couleur and lettre and couleur.rstrip('s')!=lettre and {couleur.rstrip('s'),lettre}!={'rouge','noir'}: return None
    n=len(mots)
    if len(queue)<n: return None
    fin=queue[-n:]
    if not all(sousseq(x,m) for x,m in zip(fin,mots)): return None
    exact=sum(x==m for x,m in zip(fin,mots))
    return (n, 1 if couleur and lettre else 0, exact)
IGP=[l for l in L if l['siqo']=='IGP' and len(l['code_inao'])==8]
groupes=collections.defaultdict(list)
for l in IGP: groupes[l['code_inao'][6:8]].append(l)
res=[]
for s,ls in sorted(groupes.items()):
    ecrit=collections.Counter(l['cepage'] for l in ls if l['cepage'] and ',' not in l['cepage'])
    abr=collections.Counter()
    for l in ls:
        if l['cepage']: continue
        q=norm(l['libelle']).replace(norm(l['appellation']),' ').split()
        sc=[(abrege(q,c),c) for c in ceps]
        sc=[x for x in sc if x[0]]
        if sc:
            best=max(x[0] for x in sc); top=[c for v,c in sc if v==best]
            top=[h for h in top if not any(h!=k and norm(h) in norm(k) for k in top)]
            if len(top)==1: abr[top[0]]+=1
    tous=ecrit+abr
    res.append((s,len(ls),ecrit,abr,tous))
coh=[r for r in res if len(r[4])==1]; mel=[r for r in res if len(r[4])>1]; rien=[r for r in res if not r[4]]
print('suffixes',len(res),'un seul cépage',len(coh),'plusieurs',len(mel),'aucun',len(rien))
print('lignes couvertes par un suffixe cohérent', sum(r[1] for r in coh), 'sur', len(IGP))
for r in mel: print('MEL',r[0],r[1],r[4].most_common(4))
for r in rien[:20]: print('RIEN',r[0],r[1],[l['libelle'] for l in groupes[r[0]][:2]])
w=csv.writer(open('/home/claude/livraison/codes_inao_suffixes_cepages.csv','w',newline='',encoding='utf-8-sig'),delimiter=';')
w.writerow(['Suffixe (2 derniers caractères)','Cépage proposé','Fiabilité','Lignes IGP avec ce suffixe','Libellés avec le cépage en toutes lettres','Libellés avec le cépage abrégé','Autres cépages lus','Exemple de libellé'])
fi=collections.Counter(); choix={}
for s_,n,e,a,t in res:
    # un nom tronqué (« Muscat », « Sauvignon ») s'efface devant le nom complet qui le prolonge
    t=collections.Counter({k:v for k,v in t.items() if not any(o!=k and o.startswith(k+' ') or (o!=k and o.startswith(k) and k in ('Muscat',)) for o in t)}) or t
    e=collections.Counter({k:v for k,v in e.items() if k in t})
    a=collections.Counter({k:v for k,v in a.items() if k in t})
    bases={k.split(' ')[0] for k in t}
    variantes=[k for k in t if ' ' in k and k.split(' ')[-1] in ('blanc','gris','rose','noir','rouge')]
    if len(t)>1 and len(bases)==1 and len(variantes)==1:
        # « Sauvignon » (libellé tronqué) et « Sauvignon gris » (lettre G) : la lettre de couleur tranche
        top=variantes[0]; f='Couleur donnée par la lettre (B, N, G, RS)'
    elif e: top=e.most_common(1)[0][0]; f='Écrit en toutes lettres' if len(e)==1 else 'À choisir : plusieurs cépages écrits'
    elif a: top=a.most_common(1)[0][0]; f='Abrégé dans le libellé' if len(a)==1 else 'À choisir : plusieurs lectures'
    else: top=''; f='À choisir : non trouvé'
    fi[f]+=1
    choix[s_]=(top,f)
    autres=', '.join(f'{k} ({v})' for k,v in t.most_common() if k!=top)
    w.writerow([s_,top,f,n,e.get(top,0),a.get(top,0),autres,groupes[s_][0]['libelle']])
print(fi)

import json; json.dump(choix, open('/tmp/gamma/choix.json','w'), ensure_ascii=False)
for s_,(top,f) in sorted(choix.items()):
    if f.startswith('À choisir'): print(s_, top, f, [ (k,v) for k,v in dict(next(r for r in res if r[0]==s_)[4]).items()], groupes[s_][0]['libelle'])
