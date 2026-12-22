"""Picks assets/data/puzzles.txt out of the Lichess puzzle database (CC0,
https://database.lichess.org/#puzzles). The file is in random order, so the
first part of it is a fair sample: a partial download works.
Usage: python3 tool/build_puzzles.py lichess_db_puzzle.csv.zst [rows]"""
import collections, io, random, re, sys, zstandard

src = open('lib/core/repertoire.dart', encoding='utf8').read()
OPEN = []
for m in re.finditer(r"  Opening\(\s*'(\w+)', '[^']*', white: (\w+),.*?families: \[(.*?)\],", src, re.S):
    fam = re.findall(r"'((?:\\'|[^'])*)'", m[3])
    OPEN.append((m[1], m[2] == 'true', tuple(re.sub(r"[ :]+", '_', f.replace("\\'", '')) for f in fam)))
assert len(OPEN) == src.count('  Opening(\n'), len(OPEN)

ENDS = ['pawnEndgame', 'rookEndgame', 'bishopEndgame', 'knightEndgame', 'queenEndgame']
SHOW = ['mateIn1', 'mateIn2', 'mateIn3', 'fork', 'pin', 'skewer', 'discoveredAttack', 'doubleCheck', 'backRankMate',
        'smotheredMate', 'trappedPiece', 'hangingPiece', 'deflection', 'attraction', 'removeTheDefender',
        'interference', 'intermezzo', 'promotion', 'zugzwang', 'sacrifice', 'defensiveMove', 'quietMove',
        'exposedKing', 'kingsideAttack', 'queensideAttack', 'attackingF2F7', 'advancedPawn', 'crushing', 'advantage', 'equality']
want = collections.defaultdict(list)
limit = int(sys.argv[2]) if len(sys.argv) > 2 else 900000
f = io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(open(sys.argv[1], 'rb')), encoding='utf8')
next(f)
for read, line in enumerate(f):
    if read >= limit: break
    try: pid, fen, moves, rating, dev, pop, plays, themes, _, tags = line.rstrip('\n').split(',')[:10]
    except ValueError: continue
    r = int(rating)
    if int(pop) < 88 or int(plays) < 500 or int(dev) > 100 or not 400 <= r <= 2300: continue
    t = themes.split()
    phase = 'e' if 'endgame' in t else 'o' if 'opening' in t else 'm'
    solver_white = fen.split(' ')[1] == 'b'          # the file starts one move early
    ids = [i for i, w, fam in OPEN if w == solver_white and any(x.startswith(fam) for x in tags.split())]
    end = next((x for x in ENDS if x in t), '')
    show = next((x for x in SHOW if x in t), '')
    row = '|'.join([pid, fen, moves, rating, phase, end, show, ','.join(ids)])
    band = r // 150
    for i in ids: want[(i, phase, band)].append(row)
    if end: want[('end', end, band)].append(row)
    want[('any', phase, band)].append(row)

random.seed(7)
keep = {}
for (kind, sub, band), rows in sorted(want.items()):
    n = 14 if kind == 'end' else 22 if kind == 'any' else 6
    for row in random.sample(rows, min(n, len(rows))): keep[row.split('|')[0]] = row
rows = sorted(keep.values(), key=lambda r: int(r.split('|')[3]))
open('assets/data/puzzles.txt', 'w').write('\n'.join(rows))
print(read, 'read;', len(rows), 'kept')
c = collections.Counter()
for r in rows:
    p = r.split('|')
    for i in p[7].split(','): c[i, p[4]] += 1
for i, _, _ in OPEN: print(i, *(f'{k}={c[i, k]}' for k in 'ome'))
