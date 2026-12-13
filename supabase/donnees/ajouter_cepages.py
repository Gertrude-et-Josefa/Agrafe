# Ajoute la colonne « cepage » au référentiel viticole.
# Source unique : la liste des cépages de cuve fournie (cepages_de_cuve.csv).
# Un cépage est retenu seulement s'il est écrit dans le libellé, hors nom de l'appellation
# (« Muscat de Rivesaltes » ne donne pas « Muscat »). Rien n'est déduit.
import csv, re, sys, unicodedata
D = __file__.rsplit('/', 1)[0] + '/'
entree, sortie = sys.argv[1], sys.argv[2]

def norm(s):
    return unicodedata.normalize('NFD', s or '').encode('ascii', 'ignore').decode().lower()

liste = list(csv.DictReader(open(D + 'cepages_de_cuve.csv', encoding='utf-8')))
# « Muscat » sans précision (Alsace : « Alsace vendanges tardives Muscat ») : écrit tel quel, choix validé
liste.append({'cepage': 'Muscat', 'couleur_baie': ''})
noms = [r['cepage'] for r in liste]
couleur_de = {r['cepage']: r['couleur_baie'] for r in liste}
# Un cépage existe souvent en plusieurs couleurs (Grenache, Grenache blanc, Grenache gris) :
# la lettre de couleur écrite après le nom (B, N, G, RS, R) désigne la variante.
LETTRES = {'b': 'Blanche', 'n': 'Noire', 'g': 'Grise', 'rs': 'Rose', 'r': 'Rouge'}
def variante(nom, lettre):
    voulu = LETTRES.get(lettre)
    if not voulu or couleur_de.get(nom) == voulu:
        return nom
    base = nom.split(' ')[0]
    autres = [n for n in noms if (n == base or n.startswith(base + ' ')) and couleur_de.get(n) == voulu
              and norm(n).replace(norm(base), '', 1).strip() in ('', 'blanc', 'noir', 'gris', 'rose', 'rouge')]
    return autres[0] if len(autres) == 1 else nom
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
    # « Muscat » seul n'est retenu qu'en AOP (Alsace) ; en IGP le suffixe du code donne le muscat exact
    if vus == ['Muscat'] and l.get('siqo') != 'AOP':
        vus = []
    # lettre de couleur en fin de libellé (« GRENACHE G ») : la bonne variante du cépage
    fin = re.findall(r'[a-z]+', norm(l['libelle']))
    lettre = fin[-1] if fin and fin[-1] in LETTRES else None
    if lettre and len(vus) == 1:
        vus = [variante(vus[0], lettre)]
    l['cepage'] = ', '.join(sorted(vus, key=lambda n: norm(l['libelle']).find(norm(n.split(' ')[0]))))
    trouves += bool(vus)
w = csv.DictWriter(open(sortie, 'w', encoding='utf-8', newline=''), fieldnames=champs)
w.writeheader()
w.writerows(lignes)
print(f'{trouves} lignes avec cépage sur {len(lignes)}')
