"""Simulation des coups de pioche de DigService (copie de Dig.Hit) : coups minuscules et caisses ratées, avant / après Power Dig (Config.Dig.powerDig). Lancer : python dig_power_sim.py [coups par fouille]"""
import math, random, statistics, sys

G = 4
MAXSIDE = 10
REVEAL = 0.8
BOXES = {"Basic": (1, 1), "Rare": (2, 1), "Epic": (2, 2), "Legendary": (3, 2)}
WEIGHTS = {"Basic": 60, "Rare": 27, "Epic": 10, "Legendary": 3}
REGIONS = {
    3: dict(layers=3, hp=3.5, box=(3, 4), shape=[".######.", "########", "########", "########", ".######.", "..####.."]),
    4: dict(layers=4, hp=4.0, box=(3, 5), shape=["...####...", "##########", "##########", "##########", "##########", "..######.."]),
}


def session(reg):
    shape = reg["shape"]
    h, w = len(shape), max(len(r) for r in shape)
    cells = {}
    for y, row in enumerate(shape):
        for x, ch in enumerate(row):
            if ch == "#":
                cells[y * w + x + 1] = True
    W, H = w * G, h * G
    gn, gr, gb = {}, {}, {}
    blockOpen = {}
    for bi in cells:
        bx, by = (bi - 1) % w, (bi - 1) // w
        for dy in range(1, G + 1):
            for dx in range(1, G + 1):
                g = (by * G + dy - 1) * W + bx * G + dx
                gn[g], gr[g], gb[g] = reg["layers"], 0, bi
        blockOpen[bi] = 0
    occupied, boxes = {}, []
    n = random.randint(*reg["box"])
    kinds = random.choices(list(WEIGHTS), list(WEIGHTS.values()), k=n)
    kinds.sort(key=lambda k: -list(BOXES).index(k))
    for k in kinds:
        bw, bh = BOXES[k]
        if random.random() < 0.5:
            bw, bh = bh, bw
        spots = []
        for y in range(1, h - bh + 2):
            for x in range(1, w - bw + 2):
                lst = [(y + dy - 1) * w + (x + dx) for dy in range(bh) for dx in range(bw)]
                if all(i in cells and i not in occupied for i in lst):
                    spots.append(lst)
        if spots:
            lst = random.choice(spots)
            boxes.append(dict(kind=k, cells=lst, seen=False, found=False))
            for i in lst:
                occupied[i] = len(boxes) - 1
    return dict(W=W, H=H, w=w, gn=gn, gr=gr, gb=gb, blockOpen=blockOpen, occupied=occupied, boxes=boxes)


def open_block(s, bi):
    w, W = s["w"], s["W"]
    bx, by = (bi - 1) % w, (bi - 1) // w
    for dy in range(1, G + 1):
        for dx in range(1, G + 1):
            g = (by * G + dy - 1) * W + bx * G + dx
            if s["gr"][g] < s["gn"][g]:
                s["gr"][g] = s["gn"][g]
                s["blockOpen"][bi] += 1


def hit(s, g, chunkArea, rule, p):
    W, H, gn, gr = s["W"], s["H"], s["gn"], s["gr"]
    gx, gy = (g - 1) % W + 1, (g - 1) // W + 1
    lo = rule["areaLo"][p]
    area = chunkArea * (lo + (1.25 - lo) * random.random())
    alo, ahi = rule["aspect"][p]
    cw = min(MAXSIDE, max(1, math.floor(math.sqrt(area) * (alo + (ahi - alo) * random.random()) + 0.5)))
    ch = min(MAXSIDE, max(1, math.floor(area / cw + 0.5)))
    x0 = gx - cw // 2 + (random.randint(0, 1) if cw % 2 == 0 else 0)
    y0 = gy - ch // 2 + (random.randint(0, 1) if ch % 2 == 0 else 0)
    x1, y1 = min(W, x0 + cw - 1), min(H, y0 + ch - 1)
    x0, y0 = max(1, x0), max(1, y0)
    if gr[g] < gn[g]:
        L = gr[g]
    else:
        L = None
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                j = (y - 1) * W + x
                if j in gn and gr[j] < gn[j] and (L is None or gr[j] < L):
                    L = gr[j]
    if L is None:
        return 0
    rect = [(y - 1) * W + x for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)]
    closed = [j for j in rect if j in gn and gr[j] < gn[j]]
    broken = [j for j in closed if gr[j] == L]
    # Nouvelle règle : Power Dig remplit l'éclat avec les grains des autres couches (les plus hauts d'abord)
    need = math.ceil(rule["fill"][p] * len(closed) - 1e-9)
    if len(broken) < need:
        others = sorted((j for j in closed if gr[j] != L), key=lambda j: gr[j])
        broken += others[: need - len(broken)]
    for j in broken:
        gr[j] += 1
        if gr[j] >= gn[j]:
            s["blockOpen"][s["gb"][j]] += 1
            k = s["occupied"].get(s["gb"][j])
            if k is not None:
                s["boxes"][k]["seen"] = True
    for b in s["boxes"]:
        if b["seen"] and not b["found"]:
            share = sum(s["blockOpen"][bi] for bi in b["cells"]) / (len(b["cells"]) * G * G)
            if share >= REVEAL - 1e-6:
                b["found"] = True
                for bi in b["cells"]:
                    open_block(s, bi)
    return len(broken)


def play(region, damage, p, rule, hits):
    reg = REGIONS[region]
    s = session(reg)
    chunkArea = damage / reg["hp"] * G * G
    sizes = []
    for _ in range(hits):
        if all(b["found"] for b in s["boxes"]):
            break
        target = None
        seen = [b for b in s["boxes"] if b["seen"] and not b["found"]]
        if seen:  # le joueur tape sur la caisse qu'il voit
            b = random.choice(seen)
            cand = []
            for bi in b["cells"]:
                bx, by = (bi - 1) % s["w"], (bi - 1) // s["w"]
                for dy in range(1, G + 1):
                    for dx in range(1, G + 1):
                        g = (by * G + dy - 1) * s["W"] + bx * G + dx
                        if s["gr"][g] < s["gn"][g]:
                            cand.append(g)
            if cand:
                target = random.choice(cand)
        if target is None:
            cand = [g for g, n in s["gn"].items() if s["gr"][g] < n]
            target = random.choice(cand)
        sizes.append(hit(s, target, chunkArea, rule, p))
    found = sum(b["found"] for b in s["boxes"])
    return found, len(s["boxes"]), sizes


OLD = dict(areaLo=[0.8] * 5, aspect=[(0.75, 1.3)] * 5, fill=[0] * 5)


def report(rule, label, hits):
    print(f"== {label} ({hits} coups par fouille)")
    for region in (3, 4):
        for p in range(5):
            dmg = 1.25 + 1.25 + 0.25 * p  # Stronger Shovel V + Power Dig p
            f = t = 0
            allsizes = []
            for _ in range(300):
                a, b, sz = play(region, dmg, p, rule, hits)
                f += a
                t += b
                allsizes += sz
            tiny = sum(1 for x in allsizes if x <= 3) / len(allsizes)
            print(f"  monde {region} Power Dig {p}: caisses sorties {100*f/t:5.1f}%  coups <=3 grains {100*tiny:5.1f}%  grains/coup {statistics.mean(allsizes):5.1f}")


if __name__ == "__main__":
    random.seed(1)
    hits = int(sys.argv[1]) if len(sys.argv) > 1 else 150
    NEW = dict(areaLo=[0.8, 0.9, 1.0, 1.05, 1.1], aspect=[(0.75, 1.3), (0.8, 1.2), (0.85, 1.15), (0.9, 1.1), (0.95, 1.05)],
               fill=[0, 0.4, 0.6, 0.8, 1.0])
    report(OLD, "AVANT", hits)
    random.seed(1)
    report(NEW, "APRES", hits)
