"""
Simulateur v3 de Fouilles & Musée : règles du code au 2026-12-01 (fouille de 15 s, niveaux par doubles 3/4/5,
niveau × 1,34, stand Upgrades +10 %, foreuses, Crate Shop, caisse Rare garantie, prestige qui vide les objets)
et comparaison « zones actuelles (6 × 6) » / « zones proposées (formes, sol plus dur) ».

Lancer : python tools/sim/economy_sim_v3.py [parties] [heures]
Valeurs : relues dans Config quand c'est simple (objets, arbre), sinon recopiées ci-dessous (à garder à jour).
"""
import math
import random
import re
import statistics
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = (ROOT / "src/ReplicatedStorage/Config.luau").read_text(encoding="utf-8")

# --- Valeurs recopiées de Config ---------------------------------------------------------------
RARITY = {"Common": (1, 8), "Rare": (2, 40), "Epic": (3, 200), "Legendary": (4, 1200)}  # rang, baseValue
ORDER = ["Common", "Rare", "Epic", "Legendary"]
BOXES = {
    "Basic": dict(w=1, h=1, minLayers=1, openTime=10, weights={"Common": 82, "Rare": 15, "Epic": 3, "Legendary": 0}),
    "Rare": dict(w=2, h=1, minLayers=1, openTime=30, weights={"Common": 66, "Rare": 27, "Epic": 6, "Legendary": 1}),
    "Epic": dict(w=2, h=2, minLayers=2, openTime=60, weights={"Common": 0, "Rare": 72, "Epic": 24, "Legendary": 4}),
    "Legendary": dict(w=3, h=2, minLayers=3, openTime=120, weights={"Common": 0, "Rare": 0, "Epic": 72, "Legendary": 28}),
}
BOX_ORDER = ["Basic", "Rare", "Epic", "Legendary"]
LUCK_FACTOR = {"Rare": 0.5, "Epic": 1, "Legendary": 1.5}
MAX_LEVEL, LEVEL_COPIES, LEVEL_MULT, PITY, COLLECTION_BONUS = 4, [3, 4, 5], 1.34, 30, 0.10
DIG = dict(baseTime=15, damage=1.25, guaranteedRare=6)
MUSEUM = dict(interval=2, wishInterval=12, wishReward=25, boostMult=2, boostTime=20, sellSeconds=20)
WORKERS = dict(max=3, base=250, growth=4, hit=1)
DEPOSIT_MAX, BAG_MAX = 9, 25  # 15 emplacements fixes : 9 ouverts + Bigger Drop Zone 3 × 2
UPGRADES = {"ticket": dict(mult=1.10, base=50, growth=5.5), "flow": dict(mult=1.10, base=200, growth=7)}
PRESTIGE = dict(region=2, finds=5, need=[1e8, 1e21, 1e24, 1e28], step=1e3, mult=600,
                reset=False, visit=1.0, research=0)  # reset : prestige v2 (apply_prestige_v2)
DRILLS = dict(unlock=[5e3, 2e5, 1e7, 5e8], upMult=[40, 2e3, 1e5], interval=[90, 120, 150, 180])
DRILL_CRATE = ["Basic", "Rare", "Epic", "Legendary"]
CRATE_FACTOR = 30
WORLDS = {  # mult de valeur, prix, prestiges requis, poids des caisses
    1: dict(mult=1, cost=0, prestige=0, weights={"Basic": 78, "Rare": 20, "Epic": 2, "Legendary": 0}),
    2: dict(mult=2, cost=5e4, prestige=0, weights={"Basic": 62, "Rare": 28, "Epic": 9, "Legendary": 1}),
    3: dict(mult=2e2, cost=1e12, prestige=1, weights={"Basic": 48, "Rare": 33, "Epic": 15, "Legendary": 4}),
    4: dict(mult=2e4, cost=1e15, prestige=1, weights={"Basic": 36, "Rare": 35, "Epic": 21, "Legendary": 8}),
    5: dict(mult=2e6, cost=1e18, prestige=1, weights={"Basic": 0, "Rare": 40, "Epic": 35, "Legendary": 25}),
}


def square(n):
    return ["#" * n] * n


# Zones de fouille : forme (# = bloc), couches, PV par couche, nombre de caisses
SOIL = {
    "actuel": {
        1: dict(mask=square(6), layers=(1, 2), hp=1.5, count=(2, 2)),
        2: dict(mask=square(6), layers=(2, 2), hp=2.5, count=(2, 3)),
        3: dict(mask=square(6), layers=(2, 3), hp=3, count=(2, 4)),
        4: dict(mask=square(6), layers=(3, 3), hp=3.5, count=(3, 4)),
        5: dict(mask=square(6), layers=(3, 4), hp=4, count=(3, 4)),
    },
    "proposé": {
        1: dict(mask=[".####.", "######", "######", "######"], layers=(1, 3), hp=2, count=(2, 2)),  # 22
        2: dict(mask=[".#####.", "#######", "#######", "#######", "##...##"], layers=(2, 3), hp=3, count=(2, 3)),  # 30
        3: dict(mask=[".######.", "########", "########", "########", ".######.", "..####.."],
                layers=(2, 4), hp=3.5, count=(3, 4)),  # 40
        4: dict(mask=["...####...", "##########", "##########", "##########", "##########", "..######.."],
                layers=(3, 4), hp=4, count=(3, 5)),  # 50
        5: dict(mask=["...######...", "..########..", ".##########.", "############", "############", "############"],
                layers=(3, 5), hp=4.5, count=(4, 5)),  # 60
    },
}

SOIL["proposé dur"] = {r: dict(v) for r, v in SOIL["proposé"].items()}
for r, hp in {3: 6, 4: 10, 5: 15}.items():
    SOIL["proposé dur"][r]["hp"] = hp

# Objets : relus dans Config ; ceux qui manquent (répartition prévue) sont ajoutés en objets fictifs
ARTIFACTS = {}
for m in re.finditer(r'\{ id = "(\w+)", region = (\d), rarity = "(\w+)"', CONFIG):
    ARTIFACTS[m.group(1)] = (int(m.group(2)), m.group(3))
PLANNED = {4: {"Legendary": 2}, 5: {"Epic": 2, "Legendary": 4}}
for r, want in PLANNED.items():
    for ra, n in want.items():
        have = sum(1 for rr, rar in ARTIFACTS.values() if rr == r and rar == ra)
        for i in range(have, n):
            ARTIFACTS[f"fictif_r{r}_{ra}_{i}"] = (r, ra)
POOL = {r: {k: [i for i, (rr, ra) in ARTIFACTS.items() if rr == r and ra == k] for k in RARITY} for r in WORLDS}

# Arbre de recherche : relu dans Config.TreeSeries
NODES = {}
for m in re.finditer(r'\{ id = "(\w+)",(?: tag = "[^"]*",)? branch = "(\w+)".*?effect = \{ (\w+) = ([\w.]+) \},\s*'
                     r'costs = \{ ([\d, ]+) \}(.*?)\}\s*,?\n', CONFIG, re.S):
    sid, branch, ek, ev, costs, rest = m.groups()
    parent = re.search(r'parent = "(\w+)"', rest)
    costs = [int(c) for c in costs.split(",")]
    for i, c in enumerate(costs, 1):
        nid = sid if len(costs) == 1 else f"{sid}_{i}"
        req = ([parent.group(1)] if parent else []) if i == 1 else [f"{sid}_{i - 1}"]
        NODES[nid] = dict(key=ek, val=True if ev == "true" else float(ev), cost=c, req=req,
                          permit=branch == "permit", branch=branch)
PREF = {"museum": 0, "dig": 1, "box": 2, "luck": 3, "permit": -1}


class Player:
    def __init__(self, persona, soil, seed, keep=None):
        self.p, self.soil, self.rng = persona, SOIL[soil], random.Random(seed)
        self.t = 0.0
        self.money = self.run_earned = 0.0
        self.research = self.permits = 0
        self.nodes, self.collections, self.drills, self.prestige = set(), set(), [], 0
        if keep and PRESTIGE["reset"]:  # prestige v2 : tout repart de zéro sauf permis (rendus), collections
            spent = sum(NODES[n]["cost"] for n in keep.nodes if NODES[n]["permit"])
            self.permits = keep.permits + spent + 1
            self.research = PRESTIGE["research"]
            self.collections, self.prestige = set(keep.collections), keep.prestige + 1
        elif keep:  # après un prestige : arbre, recherche, permis, collections, foreuses
            self.nodes, self.research, self.permits = set(keep.nodes), keep.research, keep.permits + 1
            self.collections, self.drills, self.prestige = set(keep.collections), list(keep.drills), keep.prestige + 1
        self.artifacts = {}  # id -> [niveau, doubles]
        self.region, self.regions = 1, {1}
        self.workers = self.pity = self.digs = self.crates_dug = 0
        self.rare_gift = keep is not None
        self.first_leg = keep is not None and keep.first_leg
        self.deposits, self.bag, self.obtained = [], [], set()
        self.up = {"ticket": 0, "flow": 0}
        self.drill_t = [0.0] * len(self.drills)
        self.log = []
        self.done = False

    # --- effets et revenus ---
    def eff(self):
        e = dict(damage=0, time=0, hints=0, visitorMult=0, valueMult=0, wishMult=0, luck=0, pityReduce=0,
                 extraBoxes=0, openSpeed=0, crit=0, doubleFind=0, depositSlots=0, workers=False, keeper=False)
        for n in self.nodes:
            d = NODES[n]
            e[d["key"]] = True if d["val"] is True else e[d["key"]] + d["val"]
        return e

    def income_mult(self, e):
        return ((1 + e["valueMult"]) * UPGRADES["ticket"]["mult"] ** self.up["ticket"]
                * PRESTIGE["mult"] ** self.prestige * (1 + len(self.collections) * COLLECTION_BONUS))

    def interval(self, e):
        return MUSEUM["interval"] / ((1 + e["visitorMult"]) * UPGRADES["flow"]["mult"] ** self.up["flow"]
                                     * PRESTIGE["visit"] ** self.prestige)

    def value(self, aid, e):
        r, ra = ARTIFACTS[aid]
        return RARITY[ra][1] * WORLDS[r]["mult"] * LEVEL_MULT ** (self.artifacts[aid][0] - 1) * self.income_mult(e)

    def ips(self, e=None):
        e = e or self.eff()
        return sum(self.value(a, e) for a in self.artifacts) / self.interval(e)

    def earn(self, x):
        self.money += x
        self.run_earned += x

    def advance(self, dt, in_museum):
        e = self.eff()
        base = self.ips(e)
        if base > 0:
            wishes = dt / MUSEUM["wishInterval"] * in_museum * self.p["wishCatch"]
            avg = sum(self.value(a, e) for a in self.artifacts) / len(self.artifacts)
            self.earn(wishes * MUSEUM["wishReward"] * avg * (1 + e["wishMult"]))
            boost = min(1.0, wishes * MUSEUM["boostTime"] / dt) if dt > 0 else 0
            self.earn(base * dt * (1 + boost * (MUSEUM["boostMult"] - 1)))
        # foreuses : une caisse de leur rareté toutes les interval[rang] s, dans le sac (25 max)
        for i, rank in enumerate(self.drills):
            self.drill_t[i] += dt
            while self.drill_t[i] >= DRILLS["interval"][rank]:
                self.drill_t[i] -= DRILLS["interval"][rank]
                if len(self.bag) < BAG_MAX:
                    self.bag.append((DRILL_CRATE[rank], self.region))
                    self.obtained.add((DRILL_CRATE[rank], self.region))
        self.t += dt

    # --- fouille ---
    def dig(self):
        e = self.eff()
        S, W = self.soil[self.region], WORLDS[self.region]
        cells = [(x, y) for y, row in enumerate(S["mask"]) for x, ch in enumerate(row) if ch == "#"]
        cellset = set(cells)
        layers = {c: self.rng.randint(*S["layers"]) for c in cells}
        occ, boxes = {}, []

        def place(kind):
            d = BOXES[kind]
            w, h = (d["h"], d["w"]) if self.rng.random() < 0.5 else (d["w"], d["h"])
            spots = [[(x + dx, y + dy) for dy in range(h) for dx in range(w)] for (x, y) in cells]
            spots = [s for s in spots if all(c in cellset and c not in occ for c in s)]
            if not spots:
                return False
            s = self.rng.choice(spots)
            boxes.append(dict(kind=kind, cells=s))
            for c in s:
                occ[c] = len(boxes) - 1
                layers[c] = max(layers[c], d["minLayers"])
            return True

        count = self.rng.randint(*S["count"]) + int(e["extraBoxes"])
        lw = {k: v * (1 + LUCK_FACTOR.get(k, 0) * e["luck"]) for k, v in W["weights"].items()}
        kinds = [self.rng.choices(list(lw), weights=list(lw.values()))[0] for _ in range(count)]
        if self.digs <= 2 and kinds:
            kinds[0] = "Basic"
        if kinds and not self.rare_gift and self.crates_dug + count >= DIG["guaranteedRare"]:
            if all(k == "Basic" for k in kinds):
                kinds[-1] = "Rare"
        for k in sorted(kinds, key=BOX_ORDER.index, reverse=True):
            place(k)

        dmg, crit = DIG["damage"] + e["damage"], min(0.5, e["crit"])
        hp = {c: layers[c] * S["hp"] for c in cells}
        cleared = set()
        duration = DIG["baseTime"] + e["time"]
        my_hits = int(duration * self.p["taps"])
        worker_hits = int((duration - 1) * self.workers / WORKERS["hit"]) if e["workers"] else 0

        def hit(c, crit_ok):
            hp[c] -= hp[c] if (crit_ok and self.rng.random() < crit) else dmg
            if hp[c] <= 1e-6:
                cleared.add(c)

        hinted = sorted(range(len(boxes)), key=lambda b: -len(boxes[b]["cells"]))[: int(e["hints"])]
        targets = [c for b in hinted for c in boxes[b]["cells"]]
        order = cells[:]
        self.rng.shuffle(order)
        hits = 0
        while hits < my_hits and len(cleared) < len(cells):
            target = next((c for c in targets if c not in cleared), None) or next(c for c in order if c not in cleared)
            hit(target, True)
            hits += 1
            if target in cleared and target in occ:
                targets.extend(c for c in boxes[occ[target]]["cells"] if c not in cleared)
        for _ in range(worker_hits):
            rest = [c for c in cells if c not in cleared]
            if not rest:
                break
            hit(self.rng.choice(rest), False)
        found = [b["kind"] for b in boxes if all(c in cleared for c in b["cells"])]
        self.digs += 1
        self.crates_dug += len(found)
        if "Rare" in found or "Epic" in found or "Legendary" in found:
            self.rare_gift = True
        for k in found:
            self.obtained.add((k, self.region))
            if len(self.bag) < BAG_MAX:
                self.bag.append((k, self.region))
        return max(5.0, min(duration, hits / self.p["taps"])), len(found), len(cleared) / len(cells)

    # --- caisses ---
    def roll(self, kind, region, e):
        w = {k: v * (1 + LUCK_FACTOR.get(k, 0) * e["luck"]) for k, v in BOXES[kind]["weights"].items()}
        rar = self.rng.choices(list(w), weights=list(w.values()))[0]
        if RARITY[rar][0] < 3 and self.pity + 1 >= PITY - e["pityReduce"]:
            rar = "Epic"
        self.pity = 0 if RARITY[rar][0] >= 3 else self.pity + 1
        pool, r = POOL[region], rar
        while not pool[r] and ORDER.index(r) > 0:
            r = ORDER[ORDER.index(r) - 1]
        k = ORDER.index(rar)
        while not pool[r] and k < 3:
            k += 1
            r = ORDER[k]
        return self.rng.choice(pool[r])

    def grant(self, aid):
        e = self.eff()
        r, ra = ARTIFACTS[aid]
        o = self.artifacts.get(aid)
        if not o:
            self.artifacts[aid] = [1, 0]
            self.research += 1
            if ra == "Legendary" and not self.first_leg:
                self.first_leg = True
                self.permits += 1
            if r not in self.collections and all(a in self.artifacts for a in ARTIFACTS if ARTIFACTS[a][0] == r):
                self.collections.add(r)
                self.permits += 1
                self.mark(f"collection monde {r}")
        elif o[0] < MAX_LEVEL:
            o[1] += 1
            if o[1] >= LEVEL_COPIES[o[0] - 1]:
                o[0] += 1
                o[1] = 0
                self.research += 1
        else:
            self.earn(self.value(aid, e) / self.interval(e) * MUSEUM["sellSeconds"])

    def museum_visit(self):
        e = self.eff()
        ready = [d for d in self.deposits if d[0] <= self.t]
        self.deposits = [d for d in self.deposits if d[0] > self.t]
        for _, kind, region in ready:
            self.grant(self.roll(kind, region, e))
            if e["doubleFind"] and self.rng.random() < e["doubleFind"]:
                self.grant(self.roll(kind, region, e))
        slots = DEPOSIT_MAX + e["depositSlots"]
        self.bag.sort(key=lambda b: -BOX_ORDER.index(b[0]))
        while self.bag and len(self.deposits) < slots:
            kind, region = self.bag.pop(0)
            self.deposits.append((self.t + max(1, math.ceil(BOXES[kind]["openTime"] / (1 + e["openSpeed"]))), kind, region))

    def crate_price(self, kind, region, e):
        ev = sum(w * RARITY[r][1] for r, w in BOXES[kind]["weights"].items()) / sum(BOXES[kind]["weights"].values())
        return ev * WORLDS[region]["mult"] * self.income_mult(e) * CRATE_FACTOR

    # --- dépenses (un enfant achète ce qui est vert) ---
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
        nxt = max(self.regions) + 1
        w = WORLDS.get(nxt)
        if w and self.prestige >= w["prestige"] and self.money >= w["cost"]:
            self.money -= w["cost"]
            self.regions.add(nxt)
            self.region = nxt
            self.mark(f"monde {nxt}")
        # foreuses : débloquer la suivante, sinon améliorer la moins chère
        while True:
            opts = []
            if len(self.drills) < 4:
                opts.append((DRILLS["unlock"][len(self.drills)], None))
            for i, rank in enumerate(self.drills):
                if rank < 3:
                    opts.append((DRILLS["unlock"][i] * DRILLS["upMult"][rank], i))
            if not opts:
                break
            cost, i = min(opts, key=lambda o: o[0])
            if self.money < cost:
                break
            self.money -= cost
            if i is None:
                self.drills.append(0)
                self.drill_t.append(0.0)
            else:
                self.drills[i] += 1
        e = self.eff()
        wc = WORKERS["base"] * WORKERS["growth"] ** self.workers * WORLDS[max(self.regions)]["mult"]
        if e["workers"] and self.workers < WORKERS["max"] and self.money >= wc:
            self.money -= wc
            self.workers += 1
        # Crate Shop : remplir les places libres du dépôt, avec une part de l'argent
        free = DEPOSIT_MAX + e["depositSlots"] - len(self.deposits) - len(self.bag)
        budget = self.money * self.p["crateBudget"]
        for kind in reversed(BOX_ORDER):
            if (kind, self.region) not in self.obtained:
                continue
            price = self.crate_price(kind, self.region, e)
            while free > 0 and budget >= price:
                budget -= price
                self.money -= price
                self.bag.append((kind, self.region))
                free -= 1
        while True:
            k = min(UPGRADES, key=lambda k: UPGRADES[k]["base"] * UPGRADES[k]["growth"] ** self.up[k])
            c = UPGRADES[k]["base"] * UPGRADES[k]["growth"] ** self.up[k]
            if self.money < c:
                break
            self.money -= c
            self.up[k] += 1
        # monde à fouiller : le meilleur, sauf s'il manque des objets dans un monde fini plus bas (retour en arrière)
        self.region = max(self.regions)
        # assez gagné pour le prestige mais pas assez d'objets du monde 2 : il retourne y creuser
        if not PRESTIGE["reset"] and self.run_earned >= self.need() and 2 in self.regions and                 sum(1 for a in self.artifacts if ARTIFACTS[a][0] == PRESTIGE["region"]) < PRESTIGE["finds"]:
            self.region = PRESTIGE["region"]

    def mark(self, what):
        self.log.append((self.t, what, self.ips()))

    def need(self):
        lst = PRESTIGE["need"]
        return lst[self.prestige] if self.prestige < len(lst) else lst[-1] * PRESTIGE["step"] ** (self.prestige - len(lst) + 1)

    def can_prestige(self):
        if PRESTIGE["reset"]:
            return self.run_earned >= self.need()
        finds = sum(1 for a in self.artifacts if ARTIFACTS[a][0] == PRESTIGE["region"])
        return 2 in self.regions and finds >= PRESTIGE["finds"] and self.run_earned >= self.need()

    def run(self, horizon):
        self.cleared = []
        while self.t < horizon:
            dig_t, _, frac = self.dig()
            self.cleared.append((self.region, frac))
            self.advance(dig_t, 0.0)
            self.advance(self.p["overhead"], 0.5)
            self.museum_visit()
            self.shop()
            if self.p["idle"]:
                self.advance(self.p["idle"], 1.0)
            if self.can_prestige():
                self.mark(f"PRESTIGE {self.prestige + 1}")
                self.done = True
                break


PERSONAS = {
    "enfant (mobile, lent)": dict(taps=4, overhead=35, wishCatch=0.15, idle=0, crateBudget=0.1),
    "joueur moyen": dict(taps=6, overhead=25, wishCatch=0.3, idle=5, crateBudget=0.2),
    "joueur actif (PC)": dict(taps=10, overhead=15, wishCatch=0.6, idle=5, crateBudget=0.3),
}


def chain(persona, soil, seed, hours):
    """Parties enchaînées, prestige dès que possible. Renvoie [(étape, heures cumulées)] et la part de zone vidée."""
    t0, prev, out, cleared = 0.0, None, [], {}
    while t0 < hours * 3600:
        pl = Player(persona, soil, seed * 1000 + (prev.prestige + 1 if prev else 0), keep=prev)
        pl.run(hours * 3600 - t0)
        k = pl.prestige
        for t, what, _ in pl.log:
            label = what if what.startswith(("PRESTIGE", "collection")) or k == 0 else f"{what} (après P{k})"
            out.append((label, (t0 + t) / 3600))
        for r, f in pl.cleared:
            cleared.setdefault(r, []).append(f)
        t0 += pl.t
        if not pl.done:
            break
        prev = pl
    return out, cleared


# Prix proposés le 2026-12-01 (le mur après le monde 3 disparaît) : option --prix
NEW_PRICES = dict(costs={3: 1e11, 4: 1e14, 5: 3e16}, need=[1e8, 1e19, 3e22, 1e26])


# Common du monde 1 = $1 (demande de l'auteur 2026-12-01) : valeurs ÷ 8, prix fixes ÷ 8 arrondis : option --dollar1
DOLLAR1 = dict(rarity={"Common": 1, "Rare": 5, "Epic": 25, "Legendary": 150},
               # rythme voulu par l'auteur (2026-12-01) : monde 2 à 5 min, prestige 1 à 10 min, monde 3 à 30 min,
               # prestige 2 à 45 min, puis des écarts qui grandissent (search5.py, search6.py)
               costs={2: 1e3, 3: 5e8, 4: 1e15, 5: 1e18}, need=[2.5e4, 1e12, 1e21, 1e24], step=2e3,
               ticket=6, flow=25, drills=[600, 2.5e4, 1.2e6, 6e7], worker=30)


def apply_dollar1():
    D = DOLLAR1
    for k, v in D["rarity"].items():
        RARITY[k] = (RARITY[k][0], v)
    for r, c in D["costs"].items():
        WORLDS[r]["cost"] = c
    PRESTIGE["need"][:] = D["need"]
    PRESTIGE["step"] = D["step"]
    UPGRADES["ticket"]["base"], UPGRADES["flow"]["base"] = D["ticket"], D["flow"]
    DRILLS["unlock"][:] = D["drills"]
    WORKERS["base"] = D["worker"]


def apply_visitor1():
    """Un visiteur par seconde (2026-12-01 : un Common affiche $1/s) ; revenus × 2, donc prix fixes × 2
    et récompenses calculées sur la valeur d'un visiteur × 2 pour garder le même rythme."""
    global CRATE_FACTOR
    MUSEUM["interval"] = 1
    MUSEUM["wishReward"] *= 2
    CRATE_FACTOR *= 2
    for r in WORLDS:
        WORLDS[r]["cost"] *= 2
    PRESTIGE["need"][:] = [n * 2 for n in PRESTIGE["need"]]
    UPGRADES["ticket"]["base"] *= 2
    UPGRADES["flow"]["base"] *= 2
    DRILLS["unlock"][:] = [d * 2 for d in DRILLS["unlock"]]
    WORKERS["base"] *= 2

def apply_prestige_v2(visit=1.5, research=5):
    """Prestige v2 (2026-12-01) : seul le prix compte ; remet tout à zéro (arbre, recherche, foreuses compris) ;
    bonus définitifs : × mult d'argent par visiteur, × visit visiteurs, + research points de recherche."""
    PRESTIGE.update(reset=True, visit=visit, research=research)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    runs = int(args[0]) if args else 20
    hours = float(args[1]) if len(args) > 1 else 12
    soils = list(SOIL)
    if "--prix" in sys.argv:
        for r, c in NEW_PRICES["costs"].items():
            WORLDS[r]["cost"] = c
        PRESTIGE["need"][:] = NEW_PRICES["need"]
        soils = ["proposé"]
    if "--dollar1" in sys.argv:
        apply_dollar1()
        soils = ["proposé"]
    for soil in soils:
        print(f"\n######## Zones {soil} ########")
        for name, persona in PERSONAS.items():
            ev, cl = {}, {}
            for seed in range(runs):
                out, cleared = chain(persona, soil, seed, hours)
                first = {}
                for w, t in out:
                    first.setdefault(w, t)  # 1re fois seulement (collections)
                for w, t in first.items():
                    ev.setdefault(w, []).append(t)
                for r, f in cleared.items():
                    cl.setdefault(r, []).extend(f)
            print(f"--- {name} ({runs} joueurs, {hours:g} h de jeu actif)")
            for w, v in sorted(ev.items(), key=lambda kv: statistics.median(kv[1])):
                if len(v) < runs / 2:
                    continue
                v.sort()
                print(f"  {w:<22} {fmt_h(statistics.median(v)):>7}  [{fmt_h(v[len(v) // 10])} – {fmt_h(v[len(v) * 9 // 10])}]  {len(v)}/{runs}")
            print("  zone vidée en moyenne : " + ", ".join(f"monde {r} {100 * statistics.mean(f):.0f} %" for r, f in sorted(cl.items())))


def fmt_h(h):
    m = round(h * 60)
    return f"{m // 60} h {m % 60:02d}" if m >= 60 else f"{m} min"


if __name__ == "__main__":
    main()
