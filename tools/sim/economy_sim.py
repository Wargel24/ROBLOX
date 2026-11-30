"""
Simulateur de l'économie ACTUELLE de Fouilles & Musée (mondes 1 et 2, avant le prestige).

Reproduit les règles du code (DigService, BoxService, ProgressionService, MuseumService) avec les
valeurs de src/ReplicatedStorage/Config.luau. Les objets (monde, rareté) sont relus dans Config.
Lancer : python tools/sim/economy_sim.py
"""
import math
import random
import re
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = (ROOT / "src/ReplicatedStorage/Config.luau").read_text(encoding="utf-8")

# --- Valeurs de Config (recopiées) -------------------------------------------------------------
RARITY = {"Common": (1, 1, 5), "Rare": (2, 3, 20), "Epic": (3, 8, 80), "Legendary": (4, 20, 300)}  # rank, baseValue, sell
BOXES = {
    "Basic": dict(w=1, h=1, minLayers=1, openTime=10, weights={"Common": 82, "Rare": 15, "Epic": 3, "Legendary": 0}),
    "Rare": dict(w=2, h=1, minLayers=1, openTime=30, weights={"Common": 66, "Rare": 27, "Epic": 6, "Legendary": 1}),
    "Epic": dict(w=2, h=2, minLayers=2, openTime=60, weights={"Common": 0, "Rare": 72, "Epic": 24, "Legendary": 4}),
    "Legendary": dict(w=3, h=2, minLayers=3, openTime=120, weights={"Common": 0, "Rare": 0, "Epic": 72, "Legendary": 28}),
}
LUCK_FACTOR = {"Rare": 0.5, "Epic": 1, "Legendary": 1.5}
REGIONS = {
    1: dict(layers=(1, 2), hp=1.5, cost=0, mult=1, count=(2, 3), weights={"Basic": 78, "Rare": 20, "Epic": 2, "Legendary": 0}),
    2: dict(layers=(2, 2), hp=2.5, cost=250, mult=3, count=(2, 4), weights={"Basic": 62, "Rare": 28, "Epic": 9, "Legendary": 1}),
}
MAX_LEVEL, PITY, COLLECTION_BONUS = 5, 30, 0.10
DIG = dict(grid=6, baseTime=20, damage=1.25, loose=0.5)
MUSEUM = dict(interval=2, wishInterval=12, wishReward=25, boostMult=2, boostTime=20, levelBonus=0.5)
WORKERS = dict(max=3, base=250, growth=4, hit=1)
DEPOSIT_MAX = 10
PRESTIGE_FINDS = 5

# Objets : relus dans Config.Artifacts
ARTIFACTS = {}
for m in re.finditer(r'\{ id = "(\w+)", region = (\d), rarity = "(\w+)"', CONFIG):
    ARTIFACTS[m.group(1)] = (int(m.group(2)), m.group(3))
POOL = {r: {k: [i for i, (rr, ra) in ARTIFACTS.items() if rr == r and ra == k] for k in RARITY} for r in (1, 2)}

# Arbre : relu dans Config.TreeSeries (id, effet, coûts, parent)
SERIES = []
for m in re.finditer(r'\{ id = "(\w+)", branch = "(\w+)".*?effect = \{ (\w+) = ([\w.]+) \},\s*costs = \{ ([\d, ]+) \}(.*?)\}\s*,?\n', CONFIG, re.S):
    sid, branch, ek, ev, costs, rest = m.groups()
    parent = re.search(r'parent = "(\w+)"', rest)
    SERIES.append(dict(id=sid, branch=branch, key=ek, val=(True if ev == "true" else float(ev)),
                       costs=[int(c) for c in costs.split(",")], parent=parent and parent.group(1),
                       permit=branch == "permit"))
NODES = {}
for s in SERIES:
    n = len(s["costs"])
    for i, c in enumerate(s["costs"], 1):
        nid = s["id"] if n == 1 else f'{s["id"]}_{i}'
        req = ([s["parent"]] if s["parent"] else []) if i == 1 else [f'{s["id"]}_{i-1}']
        NODES[nid] = dict(key=s["key"], val=s["val"], cost=c, req=req, permit=s["permit"], branch=s["branch"])

# Ordre de préférence d'un joueur qui veut de l'argent (à coût égal)
PREF = {"museum": 0, "dig": 1, "box": 2, "luck": 3, "permit": -1}


class Player:
    def __init__(self, persona, seed):
        self.p = persona
        self.rng = random.Random(seed)
        self.t = 0.0
        self.money = 0.0
        self.earned = 0.0
        self.research = 0
        self.permits = 0
        self.nodes = set()
        self.artifacts = {}  # id -> [level, sold]
        self.placed = []
        self.region = 1
        self.regions = {1}
        self.workers = 0
        self.pity = 0
        self.first_leg = False
        self.collections = set()
        self.deposits = []  # (ready_time, kind, region)
        self.boxes = []
        self.digs = 0
        self.log = []
        self.prestige_at = None

    # --- effets ---
    def eff(self):
        e = dict(damage=0, time=0, hints=0, visitorMult=0, valueMult=0, wishMult=0, luck=0, pityReduce=0,
                 extraBoxes=0, openSpeed=0, crit=0, doubleFind=0, depositSlots=0, workers=False, keeper=False)
        for n in self.nodes:
            d = NODES[n]
            e[d["key"]] = True if d["val"] is True else e[d["key"]] + d["val"]
        return e

    def income_mult(self, e):
        return (1 + e["valueMult"]) * (1 + len(self.collections) * COLLECTION_BONUS)

    def value(self, aid, e):
        r, ra = ARTIFACTS[aid]
        lvl = self.artifacts[aid][0]
        return RARITY[ra][1] * REGIONS[r]["mult"] * (1 + (lvl - 1) * MUSEUM["levelBonus"]) * self.income_mult(e)

    def income_per_s(self, e):
        interval = MUSEUM["interval"] / (1 + e["visitorMult"])
        return sum(self.value(a, e) for a in self.placed) / interval

    def earn(self, x):
        self.money += x
        self.earned += x

    # --- passage du temps au musée (revenus + envies) ---
    def advance(self, dt, in_museum_frac):
        e = self.eff()
        base = self.income_per_s(e)
        if base > 0:
            # Envies : une toutes les 12 s, attrapée seulement si le joueur est au musée et la voit
            wishes = dt / MUSEUM["wishInterval"] * in_museum_frac * self.p["wishCatch"]
            avg_val = sum(self.value(a, e) for a in self.placed) / len(self.placed)
            self.earn(wishes * MUSEUM["wishReward"] * avg_val * (1 + e["wishMult"]))
            boost_frac = min(1.0, wishes * MUSEUM["boostTime"] / dt) if dt > 0 else 0
            self.earn(base * dt * (1 + boost_frac * (MUSEUM["boostMult"] - 1)))
        self.t += dt

    # --- fouille ---
    def dig(self):
        e = self.eff()
        R = REGIONS[self.region]
        n = DIG["grid"]
        layers = [self.rng.randint(*R["layers"]) for _ in range(n * n)]
        occ = {}
        boxes = []

        def place(kind):
            d = BOXES[kind]
            w, h = d["w"], d["h"]
            if self.rng.random() < 0.5:
                w, h = h, w
            for _ in range(40):
                x, y = self.rng.randint(0, n - w), self.rng.randint(0, n - h)
                cells = [(y + dy) * n + x + dx for dy in range(h) for dx in range(w)]
                if all(c not in occ for c in cells):
                    boxes.append(dict(kind=kind, cells=cells))
                    for c in cells:
                        occ[c] = len(boxes) - 1
                        layers[c] = max(layers[c], d["minLayers"])
                    return

        if self.digs <= 2:
            place("Basic")
        w = {k: v * (1 + LUCK_FACTOR.get(k, 0) * e["luck"]) for k, v in R["weights"].items()}
        for _ in range(self.rng.randint(*R["count"]) + int(e["extraBoxes"])):
            place(self.rng.choices(list(w), weights=list(w.values()))[0])
        loose = None
        if self.rng.random() < DIG["loose"]:
            free = [i for i in range(n * n) if i not in occ]
            com = POOL[self.region]["Common"] or POOL[self.region]["Rare"]
            if free and com:
                loose = (self.rng.choice(free), self.rng.choice(com))

        dmg = DIG["damage"] + e["damage"]
        crit = min(0.5, e["crit"])
        hp = [layers[i] * R["hp"] for i in range(n * n)]
        cleared = set()
        duration = DIG["baseTime"] + e["time"]
        my_hits = int(duration * self.p["taps"])
        worker_hits = int((duration - 1) * self.workers / WORKERS["hit"]) if e["workers"] else 0

        def hit(i, crit_ok):
            if i in cleared:
                return
            hp[i] -= hp[i] if (crit_ok and self.rng.random() < crit) else dmg
            if hp[i] <= 1e-6:
                cleared.add(i)

        # Ordre du joueur : box signalées par les indices, puis cases au hasard ; dès qu'une case
        # cachant une box est vidée, il finit la box (il la voit apparaître)
        hinted = sorted(range(len(boxes)), key=lambda b: -len(boxes[b]["cells"]))[: int(e["hints"])]
        targets = [c for b in hinted for c in boxes[b]["cells"]]
        order = list(range(n * n))
        self.rng.shuffle(order)
        hits = 0
        while hits < my_hits and len(cleared) < n * n:
            target = next((c for c in targets if c not in cleared), None)
            if target is None:
                target = next(c for c in order if c not in cleared)
            hit(target, True)
            hits += 1
            if target in cleared and target in occ:
                targets.extend(c for c in boxes[occ[target]]["cells"] if c not in cleared)
        for _ in range(worker_hits):
            rest = [c for c in range(n * n) if c not in cleared]
            if not rest:
                break
            hit(self.rng.choice(rest), False)
        found = [b["kind"] for b in boxes if all(c in cleared for c in b["cells"])]
        self.digs += 1
        self.boxes += [(k, self.region) for k in found]
        if loose and loose[0] in cleared:
            self.grant(loose[1])
        # temps : la fouille (ou moins si tout est vidé avant)
        tap_time = hits / self.p["taps"]
        return max(5.0, min(duration, tap_time)), len(found)

    # --- box ---
    def roll(self, kind, region, e):
        d = BOXES[kind]
        w = {k: v * (1 + LUCK_FACTOR.get(k, 0) * e["luck"]) for k, v in d["weights"].items()}
        rar = self.rng.choices(list(w), weights=list(w.values()))[0]
        if RARITY[rar][0] < 3 and self.pity + 1 >= PITY - e["pityReduce"]:
            rar = "Epic"
        self.pity = 0 if RARITY[rar][0] >= 3 else self.pity + 1
        pool = POOL[region]
        order = ["Common", "Rare", "Epic", "Legendary"]
        r = rar
        while not pool[r] and order.index(r) > 0:
            r = order[order.index(r) - 1]
        k = order.index(rar)
        while not pool[r] and k < 3:
            k += 1
            r = order[k]
        return self.rng.choice(pool[r])

    def grant(self, aid):
        e = self.eff()
        r, ra = ARTIFACTS[aid]
        o = self.artifacts.get(aid)
        if not o:
            self.artifacts[aid] = [1, 0]
            self.research += 1
            self.placed.append(aid)  # le joueur pose tout
            if ra == "Legendary" and not self.first_leg:
                self.first_leg = True
                self.permits += 1
            if r not in self.collections and all(a in self.artifacts for a in ARTIFACTS if ARTIFACTS[a][0] == r):
                self.collections.add(r)
                self.permits += 1
        elif o[0] < MAX_LEVEL:
            o[0] += 1
            self.research += 1
        else:
            self.earn(max(1, math.floor(RARITY[ra][2] * REGIONS[r]["mult"] * 0.85 ** o[1] * self.income_mult(e))))
            o[1] += 1

    def museum_visit(self):
        e = self.eff()
        slots = DEPOSIT_MAX + e["depositSlots"]
        ready = [d for d in self.deposits if d[0] <= self.t]
        self.deposits = [d for d in self.deposits if d[0] > self.t]
        for _, kind, region in ready:
            self.grant(self.roll(kind, region, e))
            if e["doubleFind"] and self.rng.random() < e["doubleFind"]:
                self.grant(self.roll(kind, region, e))
        while self.boxes and len(self.deposits) < slots:
            kind, region = self.boxes.pop(0)
            t_open = max(1, math.ceil(BOXES[kind]["openTime"] / (1 + e["openSpeed"])))
            self.deposits.append((self.t + t_open, kind, region))

    # --- dépenses ---
    def shop(self):
        while True:
            avail = [n for n, d in NODES.items() if n not in self.nodes and all(r in self.nodes for r in d["req"])
                     and (self.permits if d["permit"] else self.research) >= d["cost"]]
            if not avail:
                break
            n = min(avail, key=lambda n: (NODES[n]["cost"], PREF[NODES[n]["branch"]]))
            if NODES[n]["permit"]:
                self.permits -= NODES[n]["cost"]
            else:
                self.research -= NODES[n]["cost"]
            self.nodes.add(n)
        if 2 not in self.regions and self.money >= REGIONS[2]["cost"]:
            self.money -= REGIONS[2]["cost"]
            self.regions.add(2)
            self.region = 2
            self.mark("monde 2 débloqué")
        e = self.eff()
        while e["workers"] and self.workers < WORKERS["max"] and self.money >= WORKERS["base"] * WORKERS["growth"] ** self.workers:
            self.money -= WORKERS["base"] * WORKERS["growth"] ** self.workers
            self.workers += 1
            self.mark(f"ouvrier {self.workers}")
        # Le joueur retourne au monde 1 s'il lui manque des objets là-bas et que le monde 2 est fini
        if self.region == 2 and len(self.collections) and 2 in self.collections and 1 not in self.collections:
            self.region = 1

    def mark(self, what):
        self.log.append((self.t, what, self.money, self.income_per_s(self.eff())))

    def finds2(self):
        return sum(1 for a in self.artifacts if ARTIFACTS[a][0] == 2)

    def run(self, horizon):
        snaps = {}
        checkpoints = [300, 600, 900, 1200, 1800, 2700, 3600, 5400, 7200, 10800]
        while self.t < horizon:
            dig_t, _ = self.dig()
            self.advance(dig_t, 0.0)
            self.advance(self.p["overhead"], 0.5)  # aller au musée, poser, ouvrir, revenir
            self.museum_visit()
            self.shop()
            if self.p["idle"]:
                self.advance(self.p["idle"], 1.0)  # reste au musée à cliquer les envies
            if self.prestige_at is None and 2 in self.regions and self.finds2() >= PRESTIGE_FINDS:
                self.prestige_at = self.t
                self.mark("PRESTIGE possible")
            while checkpoints and self.t >= checkpoints[0]:
                e = self.eff()
                snaps[checkpoints.pop(0)] = dict(money=self.money, earned=self.earned, ips=self.income_per_s(e),
                                                 items=len(self.artifacts), research_spent=len(self.nodes),
                                                 workers=self.workers, region=self.region,
                                                 maxed=sum(1 for o in self.artifacts.values() if o[0] >= MAX_LEVEL),
                                                 colls=len(self.collections))
        return snaps


PERSONAS = {
    "enfant (mobile, lent)": dict(taps=4, overhead=35, wishCatch=0.15, idle=0),
    "joueur moyen": dict(taps=6, overhead=25, wishCatch=0.3, idle=5),
    "joueur actif (PC)": dict(taps=10, overhead=15, wishCatch=0.6, idle=5),
}


def fmt(n):
    for v, s in ((1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")):
        if abs(n) >= v:
            return f"{n / v:.3g}{s}"
    return f"{n:.0f}"


def main():
    horizon = 3 * 3600
    runs = 40
    for name, persona in PERSONAS.items():
        all_snaps, prest, events = [], [], {}
        for seed in range(runs):
            pl = Player(persona, seed)
            all_snaps.append(pl.run(horizon))
            prest.append(pl.prestige_at)
            for t, what, money, ips in pl.log:
                events.setdefault(what, []).append((t, money, ips))
        print(f"\n=== {name} === ({runs} parties)")
        p = [x for x in prest if x]
        print(f"Prestige possible : médiane {statistics.median(p) / 60:.1f} min ({len(p)}/{runs} parties)")
        for what, lst in sorted(events.items(), key=lambda kv: statistics.median(t for t, _, _ in kv[1])):
            if len(lst) < runs / 4:
                continue
            print(f"  {what:<20} à {statistics.median(t for t, _, _ in lst) / 60:6.1f} min  "
                  f"(argent {fmt(statistics.median(m for _, m, _ in lst))}, revenu {fmt(statistics.median(i for _, _, i in lst))}/s)")
        print(f"  {'temps':>6} | {'argent':>8} | {'gagné':>8} | {'revenu/s':>8} | objets | max | recherche | ouvriers | monde | coll.")
        for cp in sorted(all_snaps[0]):
            col = [s[cp] for s in all_snaps if cp in s]
            med = lambda k: statistics.median(c[k] for c in col)
            print(f"  {cp // 60:>4}mn | {fmt(med('money')):>8} | {fmt(med('earned')):>8} | {fmt(med('ips')):>8} | "
                  f"{med('items'):>6.0f} | {med('maxed'):>3.0f} | {med('research_spent'):>9.0f} | {med('workers'):>8.0f} | "
                  f"{med('region'):>5.0f} | {med('colls'):>4.0f}")


if __name__ == "__main__":
    main()
