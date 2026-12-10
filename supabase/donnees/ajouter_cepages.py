# Ajoute la colonne « cepage » au référentiel viticole.
# Source unique : la liste des cépages de cuve fournie (cepages_de_cuve.csv).
# Un cépage est retenu seulement s'il est écrit dans le libellé, hors nom de l'appellation
# (« Muscat de Rivesaltes » ne donne pas « Muscat »). Rien n'est déduit.
import csv, re, sys, unicodedata
D = __file__.rsplit('/', 1)[0] + '/'
entree, sortie = sys.argv[1], sys.argv[2]

def norm(s):
    return unicodedata.normalize('NFD', s or '').encode('ascii', 'ignore').decode().lower()

noms = [r['cepage'] for r in csv.DictReader(open(D + 'cepages_de_cuve.csv', encoding='utf-8'))]
motifs = [(n, re.compile(r'(?<![a-z])' + re.escape(norm(n)) + r'(?![a-z])')) for n in sorted(set(noms), key=len, reverse=True)]

lignes = list(csv.DictReader(open(entree, encoding='utf-8')))
champs = [c for c in lignes[0].keys() if c != 'cepage']
champs.insert(champs.index('couleur') + 1, 'cepage')
trouves = 0
for l in lignes:
    reste = norm(l['libelle'])
    app = norm(l['appellation'])
    if app and app in reste:
        reste = reste.replace(app, ' ', 1)
    vus = []
    for nom, motif in motifs:  # les plus longs d'abord : « Pinot gris » avant « Pinot »
        if motif.search(reste):
            vus.append(nom)
            reste = motif.sub(' ', reste)
    # dans l'ordre où ils apparaissent dans le libellé
    l['cepage'] = ', '.join(sorted(vus, key=lambda n: norm(l['libelle']).find(norm(n))))
    trouves += bool(vus)
w = csv.DictWriter(open(sortie, 'w', encoding='utf-8', newline=''), fieldnames=champs)
w.writeheader()
w.writerows(lignes)
print(f'{trouves} lignes avec cépage sur {len(lignes)}')
