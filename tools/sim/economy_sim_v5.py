"""
Simulateur v5 de Fouilles & Musée : v4 mis à jour aux règles du 2026-12-02 (9 mondes, 4 prestiges ; améliorations,
foreuses à niveaux et installation gaming au prix commun Config.LevelCost ; prestige payé avec l'argent en poche ;
caisses, places du musée et foreuses relues dans Config).

Repris des services :
- fouille « par éclats » (DigService : grains 4 × 4 par bloc, éclat = dégâts ÷ PV × 16 grains, couche visible
  seulement, coup chanceux jusqu'au fond, caisse sortie à 80 % dégagée, fin 1,3 s après la dernière caisse,
  ouvriers, 1res fouilles avec une Basic, 6e caisse Rare garantie) ;
- caisses (BoxService : chance, pity, doubles → niveaux 3/4/5, doublon au max vendu 20 s de revenu, +1 recherche
  par objet nouveau ou niveau, collections → permis + 10 %, 1re Legendary → permis, Double Find) ;
- musée (4 visiteurs/s qui paient le quart de la valeur, argent EMPILÉ sur les trésors et ramassé en passant,
  aimant, envies exaucées = 50 s de revenu de base + boost × 2 pendant 20 s, places fixes 16 / 21 / 6 par étage,
  un étage par prestige) ;
- foreuses (DrillService : pile de 6 au plus, monde au hasard parmi ceux débloqués), canapé (points de chance,
  installations), stand Upgrades (+5 %), Crate Shop, cadeau du jour, hors-ligne (4 h max à 50 %), tutoriel ;
- prestige v2 (tout remis à zéro sauf permis, collections, aimant, canapé ; × 600 argent, × 1,3 visiteurs).

Valeurs relues dans Config.luau quand c'est simple (objets, arbre, mondes), sinon recopiées ci-dessous.

  python tools/sim/economy_sim_v5.py [joueurs] [heures] [--jours=N] [--json=fichier]
"""
import json
import math
import random
import re
import statistics
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = (ROOT / "src/ReplicatedStorage/Config.luau").read_text(encoding="utf-8")

# --- Valeurs de Config -------------------------------------------------------------------------
ORDER = ["Common", "Rare", "Epic", "Legendary"]
RANK = {r: i + 1 for i, r in enumerate(ORDER)}
BASE = {"Common": 1, "Rare": 5, "Epic": 25, "Legendary": 150}
BOX_ORDER = ["Basic", "Rare", "Epic", "Legendary"]
BOXES = {
    "Basic": dict(w=1, h=1, open=10, weights={"Common": 82, "Rare": 15, "Epic": 3, "Legendary": 0}),
    "Rare": dict(w=2, h=1, open=30, weights={"Common": 66, "Rare": 27, "Epic": 6, "Legendary": 1}),
    "Epic": dict(w=2, h=2, open=60, weights={"Common": 0, "Rare": 72, "Epic": 24, "Legendary": 4}),
    "Legendary": dict(w=3, h=2, open=120, weights={"Common": 0, "Rare": 0, "Epic": 72, "Legendary": 28}),
}
LUCK_FACTOR = {"Rare": 0.5, "Epic": 1, "Legendary": 1.5}
MAX_LEVEL, LEVEL_COPIES, PITY = 3, [1, 3], 30  # niveaux 2026-12-02
LEVEL_MULT = float(re.search(r"levelMult = ([\d.]+)", CONFIG).group(1))  # relu dans Config (× 3 depuis le 2026-12-03)
INDEX_FOUND, INDEX_MAXED = 0.10, 0.35  # Config.IndexBonus (2026-12-03 : +35 % seulement au max du moment)
DIG = dict(baseTime=15, damage=1.25, grains=4, maxSide=10, critArea=2.5, reveal=0.8, maxHps=14, rareAt=6)
MUSEUM = dict(wishInterval=12, wishReward=50, boostMult=2, boostTime=20, sellSeconds=20,
              offlineCap=4 * 3600, offlineRate=0.5)
MAGNET_PRICE = 5000
DEPOSIT_MAX, BAG_MAX = 9, 25
UPGRADE_MIN_PRESTIGE = {}  # amélioration -> prestiges requis (scénario : {"flow": 1})
UPGRADES = {"ticket": dict(mult=1.05, base=12, growth=5.5), "flow": dict(mult=1.05, base=50, growth=7)}
PRESTIGE = dict(need=[5e4, 2e12, 2e21, 2e24], step=2e3, income=600, visit=1.3, research=5, permits=1)
DRILLS = dict(unlock=[1200, 5e4, 2.4e6, 1.2e8], upMult=[40, 2e3, 1e5], interval=[90, 120, 150, 180], stock=6)
WORKERS = dict(max=3, base=60, growth=4, costs=None, region=None)  # costs : prix fixes ; region : monde qui les débloque
PRACTICE = dict(luckPerDouble=0.08, base=100,
                tiers=[(1, 0), (3, 1000), (10, 1e5), (30, 5e7), (100, 2e10), (300, 1e13)])  # (gain/s, prix)
CRATE_FACTOR = 60
FLOOR_CAP = [16, 21, 6]  # places par étage (Config.FloorWorlds), étage 3 et plus : 0
DAILY = [("money", 10, 120, True), ("crate", "Rare"), ("research", 3), ("money", 60, 1200, False),
         ("crate", "Epic"), ("permits", 1), ("crate", "Legendary")]
DAILY_COOLDOWN, DAILY_STREAK = 20 * 3600, 48 * 3600

# --- Valeurs d'équilibrage relues dans Config (elles changent souvent) ------------------------------
def _nums(txt):
    return [float(x) for x in re.findall(r"[\d.]+(?:e[\d+]+)?", txt)]


def _block(name):
    m = re.search(name + r"\s*=\s*\{(.*?)\n\}", CONFIG, re.S)
    assert m, name
    return m.group(1)


_pre = _block(r"Config\.Prestige")
PRESTIGE.update(need=_nums(re.search(r"need = \{([^}]*)\}", _pre).group(1)),
                step=float(re.search(r"needStep = ([\de.]+)", _pre).group(1)),
                income=float(re.search(r"incomeMult = ([\de.]+)", _pre).group(1)),
                visit=float(re.search(r"visitorMult = ([\de.]+)", _pre).group(1)))
for _id in ("ticket", "flow"):
    _m = re.search(_id + r" = \{[^\n]*?(?:value|visitors) = ([\d.]+), steps = (\d+)(?:, minPrestige = (\d+))?", CONFIG)
    UPGRADES[_id] = dict(mult=float(_m.group(1)), steps=int(_m.group(2)))
    if _m.group(3):
        UPGRADE_MIN_PRESTIGE[_id] = int(_m.group(3))
UPGRADE_MIN_REF = float(re.search(r"Config.UpgradeMinRef = ([\d.]+)", CONFIG).group(1))
_lv = re.search(r"Config.Leveling = \{ maxSeconds = ([\d.]+) \* 3600, ratio = ([\d.]+) \}", CONFIG)
LEVELING = dict(max=float(_lv.group(1)) * 3600, ratio=float(_lv.group(2)))
_dr = _block(r"Config\.Drills")
DRILLS = dict(count=int(re.search(r"count = (\d+)", _dr).group(1)), unlock=float(re.search(r"unlock = ([\d.e]+)", _dr).group(1)),
              maxLevel=int(re.search(r"maxLevel = (\d+)", _dr).group(1)), stock=int(re.search(r"stock = (\d+)", _dr).group(1)),
              interval=_nums(re.search(r"interval = \{([^}]*)\}", _dr).group(1)),
              # prix fixes (2026-12-02) : `first` avant le prestige 1, puis déblocage `unlockRun` et `newestMult` / `olderGrowth`
              first=_nums(re.search(r"first = \{([^}]*)\}", _dr).group(1)),
              unlockRun=float(re.search(r"unlockRun = ([\de.]+)", _dr).group(1)),
              older=float(re.search(r"olderDiscount = ([\d.]+)", _dr).group(1)),
              olderGrowth=float(re.search(r"olderGrowth = ([\d.]+)", _dr).group(1)),
              newestMult=_nums(re.search(r"newestMult = \{([^}]*)\}", _dr).group(1)))  # 2026-12-03
# PRIX FIXES PAR PARTIE (Config.PriceRun / RunScale / UpgradeCost / SetupCost / DrillCost, 2026-12-02)
RUN_STEP = float(re.search(r"Config.RunScaleStep = ([\de.]+)", CONFIG).group(1))
_up = re.search(r'ticket = \{[^\n]*base = ([\de.]+), growth = ([\d.]+)', CONFIG)
UP_BASE, UP_GROWTH = float(_up.group(1)), float(_up.group(2))
_sp = re.search(r"price = \{ \{ base = ([\de.]+), growth = ([\d.]+) \}, \{ base = ([\de.]+), growth = ([\d.]+) \} \}", CONFIG)
SETUP_PRICE = [(float(_sp.group(1)), float(_sp.group(2))), (float(_sp.group(3)), float(_sp.group(4)))]


def run_scale(prestige):
    return RUN_STEP ** max(0, prestige - 1)


def upgrade_cost(level, prestige):
    return UP_BASE * UP_GROWTH ** level * run_scale(prestige)


def setup_cost(level, prestige):
    if level <= 0 and PRACTICE.get("unlock"):
        return round_price(PRACTICE["unlock"] * run_scale(prestige))  # déblocage (Config.SetupCost, 2026-12-03)
    b, g = SETUP_PRICE[min(max(prestige, 0), 1)]
    # niveaux ouverts par ce prestige : même courbe que ceux du prestige 1 (Config.SetupCost, 2026-12-03)
    k = level - PRACTICE["setupPerPrestige"] * max(0, prestige - 1)
    return b * g ** k * run_scale(prestige)


def setup_max(prestige):
    """Config.SetupMax : plus de plafond par prestige (2026-12-03, le prix freine) ; garde-fou setupMaxCap."""
    return PRACTICE["setupMaxCap"]


# Seuils des boss (Config.Bosses[i].need), compteur 🎮 jamais remis à zéro
BOSS_NEED = [float(x) for x in re.findall(r'difficulty = "[A-Z]+", color = Color3\.fromRGB\([^)]*\), need = ([\de.]+)', CONFIG)]


def drill_cost(i, level, prestige):
    """i à partir de 1 ; level 0 = déblocage ; None = pas achetable / max."""
    if i - 1 > prestige or level >= DRILLS["maxLevel"]:
        return None
    if prestige <= 0:
        return DRILLS["first"][level]
    newest = min(DRILLS["count"], prestige + 1)
    unlock = DRILLS["unlockRun"] * run_scale(prestige) / DRILLS["older"] ** (newest - i)
    if level <= 0:
        return unlock
    if newest > i:  # foreuse plus ancienne : × olderGrowth par niveau (2026-12-03)
        return unlock * DRILLS["olderGrowth"] ** level
    return unlock * DRILLS["newestMult"][level - 1]  # plus récente : multiples du déblocage (Config.Drills.newestMult)
_pr = _block(r"Config\.Practice")
PRACTICE = dict(levelBase=float(re.search(r"levelBase = ([\d.]+)", _pr).group(1)),
                levelGrowth=float(re.search(r"levelGrowth = ([\d.]+)", _pr).group(1)),
                luckPerLevel=float(re.search(r"luckPerLevel = ([\d.]+)", _pr).group(1)),
                setupPerPrestige=int(re.search(r"setupPerPrestige = (\d+)", _pr).group(1)),
                setupMaxCap=int(re.search(r"setupMaxCap = (\d+)", _pr).group(1)),
                setupGain=float(re.search(r"setupGain = ([\d.]+)", _pr).group(1)),
                gain1=20,
                # zone gaming verrouillée avant le prestige 1, puis déblocage pour presque rien (2026-12-03)
                minPrestige=int((re.search(r"minPrestige = (\d+)", _pr) or re.search(r"()", "")).group(1) or 0),
                unlock=float((re.search(r"unlock = ([\de.]+)", _pr) or re.search(r"()", "")).group(1) or 0),
                setupLuck=float((re.search(r"setupLuck = ([\d.]+)", _pr) or re.search(r"()", "")).group(1) or 0))
TUT_DONE = int(re.search(r"Config\.TutorialDone = (\d+)", CONFIG).group(1))
_bx = _block(r"Config\.Boxes")
for _k in BOX_ORDER:
    _m = re.search(_k + r" = \{[^}]*?openTime = (\d+),\s*weights = \{ Common = (\d+), Rare = (\d+), Epic = (\d+), Legendary = (\d+) \}", _bx)
    BOXES[_k]["open"] = int(_m.group(1))
    BOXES[_k]["weights"] = dict(zip(ORDER, map(int, _m.group(2, 3, 4, 5))))
CRATE_FACTOR = {k: float(v) for k, v in re.findall(r"(\w+) = (\d+)", re.search(r"priceFactor = \{([^}]*)\}", CONFIG).group(1))}


def level_cost(k, steps, ref):
    """Config.LevelCost : prix du (k + 1)-ième achat d'une chose qui en compte `steps`."""
    g = LEVELING["ratio"] ** (1 / steps)
    first = LEVELING["max"] * (g - 1) / (LEVELING["ratio"] - 1)
    return max(1, math.floor(ref * first * g ** max(0, k) + 0.5))


def practice_level(points):
    g, b = PRACTICE["levelGrowth"], PRACTICE["levelBase"]
    return math.floor(math.log(1 + max(0, points) * (g - 1) / b) / math.log(g) + 1e-9)


def drills_buyable(prestige):
    # foreuse n° i achetable à partir du prestige i - 1 (2026-12-02 : plus de foreuse offerte)
    return min(DRILLS["count"], 1 + prestige)
_wk = re.search(r"Config\.Workers = \{ max = (\d+), unlockRegion = (\d+), costs = \{([^}]*)\}", CONFIG)
if _wk:
    WORKERS.update(max=int(_wk.group(1)), region=int(_wk.group(2)), costs=_nums(_wk.group(3)))

# Mondes : relus dans Config.Regions
WORLDS = {}
for m in re.finditer(r'\{ id = (\d+), name = "([^"]+)".*?\n\s*layers = (\d+), layerHp = ([\d.]+), unlockCost = ([\de.]+), '
                     r'valueMult = ([\de.]+), boxCount = \{ (\d), (\d) \},\s*shape = \{ ([^}]*) \}.*?'
                     r'drillWeights = \{ Basic = (\d+), Rare = (\d+), Epic = (\d+), Legendary = (\d+) \}', CONFIG, re.S):
    i = int(m.group(1))
    pre = re.search(r'minPrestige = (\d)', m.group(0))
    WORLDS[i] = dict(name=m.group(2), layers=int(m.group(3)), hp=float(m.group(4)), cost=float(m.group(5)),
                     mult=float(m.group(6)), count=(int(m.group(7)), int(m.group(8))),
                     shape=re.findall(r'"([.#]+)"', m.group(9)), prestige=int(pre.group(1)) if pre else 0,
                     weights=dict(zip(BOX_ORDER, (int(m.group(k)) for k in range(10, 14)))))
assert len(WORLDS) == len(re.findall(r"\n\t\{ id = \d+, name = ", CONFIG)), WORLDS.keys()
# Config.BoxWeights (2026-12-03) : à partir du monde CrateLegendary.fromRegion, la part Legendary de chaque caisse est
# fixée (prise sur les Common, puis Rare, puis Epic) ; caisses enterrées : Config.Dig.crateWeights, mêmes partout
_clm = re.search(r"Config\.CrateLegendary = \{([^}]*)\}", CONFIG).group(1)
CRATE_LEG = {k: float(v) for k, v in re.findall(r"(\w+) = ([\d.]+)", _clm)}
DIG_CRATES = {k: float(v) for k, v in re.findall(r"(\w+) = ([\d.]+)",
              re.search(r"crateWeights = \{([^}]*)\}", CONFIG).group(1))}
SELL_SECONDS = float(re.search(r"Config\.Sell = \{\s*seconds = ([\d.]+)", CONFIG).group(1))


def box_weights(kind, region):
    w = dict(BOXES[kind]["weights"])
    if region < CRATE_LEG["fromRegion"] or kind not in CRATE_LEG:
        return w
    need = sum(w.values()) * CRATE_LEG[kind] / 100 - w["Legendary"]
    w["Legendary"] += need
    for r in ("Common", "Rare", "Epic"):
        take = min(w[r], need)
        w[r] -= take
        need -= take
    return w

# Foreuses (Config.DrillWorlds / DrillWeights, 2026-12-02) : la foreuse n sort les mondes du prestige n - 1 ; taux du
# 1er monde au niveau 1, du dernier au niveau max, en ligne droite
def drill_worlds(n):
    return sorted(i for i, w in WORLDS.items() if w["prestige"] == n - 1) or [max(WORLDS)]


def drill_weights(level, n):
    ws = drill_worlds(n)
    t = (min(max(level, 1), DRILLS["maxLevel"]) - 1) / (DRILLS["maxLevel"] - 1)
    a, b = WORLDS[ws[0]]["weights"], WORLDS[ws[-1]]["weights"]
    return {k: a[k] + (b[k] - a[k]) * t for k in BOX_ORDER}


# Objets : relus dans Config.Artifacts (seulement ceux qui existent : pas d'objets prévus fictifs)
ARTIFACTS = {}
for m in re.finditer(r'\{ id = "(\w+)", region = (\d), rarity = "(\w+)"', CONFIG):
    ARTIFACTS[m.group(1)] = (int(m.group(2)), m.group(3))
POOL = {r: {k: [a for a, (rr, ra) in ARTIFACTS.items() if rr == r and ra == k] for k in ORDER} for r in WORLDS}
VALUE = {a: BASE[ra] * WORLDS[r]["mult"] for a, (r, ra) in ARTIFACTS.items()}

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


def shape_cells(shape):
    h, w = len(shape), max(len(r) for r in shape)
    return w, h, [y * w + x for y, row in enumerate(shape) for x, ch in enumerate(row) if ch == "#"]


SHAPES = {r: shape_cells(W["shape"]) for r, W in WORLDS.items()}


def round_price(x):
    if x < 10:
        return max(1, math.floor(x + 0.5))
    step = 10 ** math.floor(math.log10(x)) / 2
    return max(step, math.floor(x / step + 0.5) * step)


def prestige_need(p):
    n = PRESTIGE["need"]
    return n[p] if p < len(n) else n[-1] * PRESTIGE["step"] ** (p - len(n) + 1)


def practice_luck(points, setup=1):
    # × multiplicateur de l'installation (Config.SetupLuckMult, 2026-12-02)
    mult = 1 + PRACTICE["setupLuck"] * (min(max(setup, 1), PRACTICE["setupMaxCap"]) - 1)
    return PRACTICE["luckPerLevel"] * practice_level(points) * mult


# Places du musée par étage : objets des mondes de Config.FloorWorlds
_fw = re.search(r"Config.FloorWorlds = \{ (.*) \}\n", CONFIG).group(1)
FLOOR_WORLDS = [[int(x) for x in re.findall(r"\d+", g)] for g in re.findall(r"\{([^}]*)\}", _fw)]
FLOOR_CAP = [sum(1 for a, (r, _) in ARTIFACTS.items() if r in ws) for ws in FLOOR_WORLDS]


# --- Profils de joueurs ---------------------------------------------------------------------------
# taps : coups de pioche par seconde ; travel : aller-retour fouille ↔ musée (boutons de téléport) ;
# per_crate : poser + ouvrir une caisse (roue, carte) ; per_item : poser un trésor ; collect : tour d'un étage
# pour ramasser l'argent empilé (× 0,35 avec l'aimant) ; shop_every : il retourne aux stands du centre toutes
# les N s (rappels UPGRADE!) ; shop_trip / lab_trip : durée de ces détours ; couch_every / couch_dur : il va
# jouer sur le canapé de temps en temps ; wish : part des envies attrapées dans le musée ; crate_budget : part
# de l'argent mise au Crate Shop ; focus : part des coups qui continuent le même trou ; idle : temps perdu par tour (menus, regarder) ; learn : hésitations du tutoriel.
PERSONAS = {
    "Enfant sur téléphone": dict(taps=3.5, travel=16, per_crate=6, per_item=6, collect=22, shop_every=300,
                                 shop_trip=20, lab_trip=14, couch_every=600, couch_dur=40, wish=0.2,
                                 crate_budget=0.1, idle=12, learn=150, focus=0.6),
    "Joueur moyen": dict(taps=5.5, travel=10, per_crate=4.5, per_item=4, collect=15, shop_every=180,
                         shop_trip=12, lab_trip=10, couch_every=900, couch_dur=25, wish=0.4,
                         crate_budget=0.25, idle=6, learn=80, focus=0.8),
    "Joueur actif (PC)": dict(taps=9, travel=6, per_crate=3, per_item=2.5, collect=10, shop_every=90,
                              shop_trip=7, lab_trip=6, couch_every=0, couch_dur=0, wish=0.7,
                              crate_budget=0.4, idle=2, learn=30, focus=0.95),
}


class Player:
    def __init__(self, persona, seed):
        self.p = persona
        self.rng = random.Random(seed)
        self.t = 0.0  # temps de jeu actif
        self.clock = 0.0  # temps réel (jours compris)
        self.money = self.run_earned = self.earned = self.bank = 0.0
        self.research = self.permits = 0
        self.prestige = 0
        self.nodes = set()
        self.collections = set()
        self.world_maxed = {}  # monde -> plus haut niveau atteint par tous ses trésors (bonus de l'Index, gardé)
        self.first_leg = False
        self.rare_gift = False
        self.magnet = False
        self.practice_points, self.setup = 0.0, 1
        # installation gaming verrouillée après un prestige (2026-12-02) et avant le prestige 1 (2026-12-03)
        self.setup_locked = PRACTICE["minPrestige"] > 0
        # compteur 🎮 des boss (2026-12-03) : mêmes points que l'entraînement, jamais remis à zéro
        self.power = 0.0
        self.bosses = 0  # boss battus (dans l'ordre : chaque seuil est plus haut que le précédent)
        self.power_marks = [1e4, 2e4, 5e4, 1e5, 2.5e5, 5e5, 1e6, 2.5e6, 5e6, 1e7, 2.5e7, 5e7, 1e8, 2.5e8, 5e8, 1e9]
        self.peak_ever = 0.0
        self.drill_bought = False
        self.tutorial = 0
        self.daily_last, self.daily_streak = -1e18, 0
        self.digs = self.crates_dug = 0
        self.boost_until = -1.0
        self.last_shop = 0.0
        self.last_couch = 0.0
        self.log = []
        self.seen = set()
        self.money_marks = [10 ** k for k in range(3, 61, 3)]
        self.reset_run()

    def reset_run(self):
        self.artifacts = {}  # id -> [niveau, doubles]
        self.placed = []
        self.regions = [1]
        self.workers = self.pity = 0
        self.deposits = []  # (prêt à, type, monde)
        self.bag = []
        self.crates_known = getattr(self, "crates_known", set())
        self.up = {"ticket": 0, "flow": 0}
        self.drills = []  # [niveau, prochaine caisse (clock), pile]
        self.peak = 0.0
        self.run_earned = 0.0
        self.money = 0.0
        self.bank = 0.0
        self.eff_cache = None

    # --- effets ---
    def eff(self):
        if self.eff_cache is None:
            e = dict(damage=0, time=0, hints=0, visitorMult=0, valueMult=0, wishMult=0, luck=0, pityReduce=0,
                     extraBoxes=0, openSpeed=0, crit=0, doubleFind=0, depositSlots=0, workers=False, keeper=False)
            for n in self.nodes:
                d = NODES[n]
                # (effet inconnu de la simulation, ex. workerArea : compté à 0 au départ, sans effet modélisé)
                e[d["key"]] = True if d["val"] is True else e.get(d["key"], 0) + d["val"]
            self.eff_cache = e
        e = dict(self.eff_cache)
        if WORKERS["region"]:
            e["workers"] = WORKERS["region"] in self.regions
        e["luck"] += practice_luck(self.practice_points, self.setup)
        return e

    def income_mult(self, e):
        return ((1 + e["valueMult"]) * UPGRADES["ticket"]["mult"] ** self.up["ticket"]
                * PRESTIGE["income"] ** self.prestige)

    def visit_mult(self, e):
        return (1 + e["visitorMult"]) * UPGRADES["flow"]["mult"] ** self.up["flow"] * PRESTIGE["visit"] ** self.prestige

    def max_level(self, r):
        """Config.MaxLevelFor (2026-12-03) : 3 au prestige où le monde s'ouvre, +1 par prestige ensuite."""
        return MAX_LEVEL + max(0, self.prestige - WORLDS[r]["prestige"])

    def item_base(self, a):
        # bonus de l'Index (Config.WorldBonus, 2026-12-03) : +10 % si le monde de l'objet est complet, +35 % de plus
        # si tous ses trésors sont au niveau max du moment (Config.WorldAtMax), rien entre les deux
        r = ARTIFACTS[a][0]
        lv = self.world_maxed.get(r, 0)
        bonus = 1 + (INDEX_FOUND if r in self.collections else 0) + (INDEX_MAXED if lv >= self.max_level(r) else 0)
        return VALUE[a] * LEVEL_MULT ** (self.artifacts[a][0] - 1) * bonus

    def ips(self, e=None):
        e = e or self.eff()
        inc = sum(self.item_base(a) for a in self.placed) * self.income_mult(e) * self.visit_mult(e)
        if inc > self.peak:
            self.peak = inc
            self.peak_ever = max(self.peak_ever, inc)
        return inc

    def capacity(self):
        return sum(FLOOR_CAP[f] if f < len(FLOOR_CAP) else 0 for f in range(self.prestige + 1))

    def floors_used(self):
        n, left, f = 0, len(self.placed), 0
        while left > 0 and f < len(FLOOR_CAP):
            n += 1
            left -= FLOOR_CAP[f]
            f += 1
        return max(1, n)

    def earn(self, x):
        self.money += x
        self.run_earned += x
        self.earned += x
        while self.money_marks and self.earned >= self.money_marks[0]:
            self.mark(f"$ gagné {fmt_money(self.money_marks.pop(0))}")

    def mark(self, what):
        if what in self.seen:
            return
        self.seen.add(what)
        self.log.append((what, self.t, self.clock, self.ips()))

    # --- le temps passe : revenus (empilés ou dans la poche), envies, foreuses ---
    def advance(self, dt, in_museum=False, on_couch=False):
        if dt <= 0:
            return
        e = self.eff()
        inc = self.ips(e)
        if inc > 0:
            boosted = max(0.0, min(self.clock + dt, self.boost_until) - self.clock)
            gain = inc * (dt + boosted * (MUSEUM["boostMult"] - 1))
            self.bank += gain  # toujours empilé sur les trésors (même pendant le tutoriel)
            # envies exaucées (après le tutoriel, dans le musée)
            if in_museum and self.tutorial >= TUT_DONE and self.placed:
                n = self.poisson(dt / MUSEUM["wishInterval"] * self.p["wish"])
                for _ in range(n):
                    a = self.rng.choice(self.placed)
                    self.earn(MUSEUM["wishReward"] * self.item_base(a) * self.income_mult(e) * (1 + e["wishMult"]))
                    self.boost_until = self.clock + self.rng.uniform(0, dt) + MUSEUM["boostTime"]
        if on_couch and not self.setup_locked:
            self.practice_points += PRACTICE["gain1"] * PRACTICE["setupGain"] ** (self.setup - 1) * dt
            self.power += PRACTICE["gain1"] * PRACTICE["setupGain"] ** (self.setup - 1) * dt
            while self.power_marks and self.power >= self.power_marks[0]:
                self.power_marks.pop(0)
            while self.bosses < len(BOSS_NEED) and self.power >= BOSS_NEED[self.bosses]:
                self.bosses += 1
                self.mark(f"Boss {self.bosses} battu" + self.suffix())
        self.tick_drills(self.clock + dt)
        self.t += dt
        self.clock += dt

    def poisson(self, lam):
        n, p, l = 0, 1.0, math.exp(-lam)
        while True:
            p *= self.rng.random()
            if p <= l:
                return n
            n += 1

    def tick_drills(self, now):
        luck = self.eff()["luck"] if self.drills else 0
        for n, d in enumerate(self.drills, start=1):
            level, at, pile = d
            iv = DRILLS["interval"][level - 1]
            worlds = [r for r in drill_worlds(n) if r in self.regions]  # débloqués seulement
            if not worlds:  # aucun de ses mondes débloqué : elle attend (DrillService, 2026-12-03)
                if now >= d[1]:
                    d[1] = now + iv
                continue
            w = {k: v * (1 + LUCK_FACTOR.get(k, 0) * luck) for k, v in drill_weights(level, n).items()}
            while now >= d[1] and len(pile) < DRILLS["stock"]:
                pile.append((self.rng.choices(list(w), weights=list(w.values()))[0], self.rng.choice(worlds)))
                d[1] += iv
            if now >= d[1]:
                d[1] = now + iv

    def offline(self, seconds):
        """Hors ligne : l'argent s'empile (4 h max à 50 %), les foreuses remplissent leur pile."""
        e = self.eff()
        self.bank += self.ips(e) * min(seconds, MUSEUM["offlineCap"]) * MUSEUM["offlineRate"]
        self.clock += seconds
        self.tick_drills(self.clock)

    # --- fouille par éclats ---
    def dig(self, tutorial=False):
        e = self.eff()
        rng = self.rng
        G = DIG["grains"]
        if tutorial:
            w, h, cells = 3, 3, list(range(9))
            layers, hp = 1, 1.0
        else:
            W_ = WORLDS[self.regions[-1]]
            w, h, cells = SHAPES[self.regions[-1]]
            layers, hp = W_["layers"], W_["hp"]
        cellset = set(cells)
        occ, boxes = {}, []

        def place(kind):
            d = BOXES[kind]
            bw, bh = (d["h"], d["w"]) if rng.random() < 0.5 else (d["w"], d["h"])
            spots = []
            for y in range(h - bh + 1):
                for x in range(w - bw + 1):
                    lst = [(y + dy) * w + x + dx for dy in range(bh) for dx in range(bw)]
                    if all(i in cellset and i not in occ for i in lst):
                        spots.append(lst)
            if not spots:
                return False
            lst = rng.choice(spots)
            boxes.append(dict(kind=kind, cells=lst, seen=False, found=False))
            for i in lst:
                occ[i] = len(boxes) - 1
            return True

        if tutorial:
            g = rng.randrange(9)
            boxes.append(dict(kind="Basic", cells=[g], seen=False, found=False))
            occ[g] = 0
        else:
            W_ = WORLDS[self.regions[-1]]
            count = rng.randint(*W_["count"]) + int(e["extraBoxes"])
            lw = {k: v * (1 + LUCK_FACTOR.get(k, 0) * e["luck"]) for k, v in DIG_CRATES.items()}
            kinds = rng.choices(list(lw), weights=list(lw.values()), k=count)
            if self.digs <= 2 and kinds:
                kinds[0] = "Basic"
            if kinds and not self.rare_gift and self.crates_dug + count >= DIG["rareAt"]:
                gi = next((i for i, k in enumerate(kinds) if k != "Basic"), len(kinds) - 1)
                if kinds[gi] == "Basic":
                    kinds[gi] = "Rare"
            for k in sorted(kinds, key=BOX_ORDER.index, reverse=True):
                place(k)

        # grains
        GW, GH = w * G, h * G
        gn = [0] * (GW * GH)
        gr = [0] * (GW * GH)
        gb = [-1] * (GW * GH)
        block_open = {c: 0 for c in cells}
        grains = []
        for c in cells:
            bx, by = c % w, c // w
            for dy in range(G):
                for dx in range(G):
                    g = (by * G + dy) * GW + bx * G + dx
                    gn[g], gb[g] = layers, c
                    grains.append(g)
        damage = DIG["damage"] + e["damage"]
        chunk = damage / hp * G * G
        crit_p = min(0.5, e["crit"])
        box_grains = [[(c // w * G + dy) * GW + (c % w) * G + dx for c in b["cells"] for dy in range(G) for dx in range(G)]
                      for b in boxes]

        def open_block(c):
            bx, by = c % w, c // w
            for dy in range(G):
                for dx in range(G):
                    g = (by * G + dy) * GW + bx * G + dx
                    if gr[g] < gn[g]:
                        gr[g] = gn[g]
                        block_open[c] += 1

        def hit(g, worker):
            gx, gy = g % GW, g // GW
            crit = crit_p > 0 and not worker and rng.random() < crit_p
            area = chunk * (0.8 + 0.45 * rng.random())
            if crit:
                area = max(area * DIG["critArea"], G * G * 1.5)
            cw = min(DIG["maxSide"], max(1, math.floor(math.sqrt(area) * (0.75 + 0.55 * rng.random()) + 0.5)))
            ch = min(DIG["maxSide"], max(1, math.floor(area / cw + 0.5)))
            x0 = gx - cw // 2 + (rng.randint(0, 1) if cw % 2 == 0 else 0)
            y0 = gy - ch // 2 + (rng.randint(0, 1) if ch % 2 == 0 else 0)
            x1, y1 = min(GW - 1, x0 + cw - 1), min(GH - 1, y0 + ch - 1)
            x0, y0 = max(0, x0), max(0, y0)
            if gn[g] and gr[g] < gn[g]:
                L = gr[g]
            else:
                L = None
                for y in range(y0, y1 + 1):
                    for x in range(x0, x1 + 1):
                        j = y * GW + x
                        if gn[j] and gr[j] < gn[j] and (L is None or gr[j] < L):
                            L = gr[j]
                if L is None:
                    return
            opened = []
            for y in range(y0, y1 + 1):
                row = y * GW
                for x in range(x0, x1 + 1):
                    j = row + x
                    nj = gn[j]
                    if nj and gr[j] < nj and (crit or gr[j] == L):
                        gr[j] = nj if crit else gr[j] + 1
                        if gr[j] >= nj:
                            opened.append(j)
                            block_open[gb[j]] += 1
            for j in opened:
                bi = occ.get(gb[j])
                if bi is not None:
                    boxes[bi]["seen"] = True
            for b in boxes:
                if b["seen"] and not b["found"]:
                    share = sum(block_open[c] for c in b["cells"]) / (len(b["cells"]) * G * G)
                    if share >= DIG["reveal"] - 1e-6:
                        b["found"] = True
                        for c in b["cells"]:
                            open_block(c)

        def random_grain():
            for _ in range(30):
                g = rng.choice(grains)
                if gr[g] < gn[g]:
                    return g
            rest = [g for g in grains if gr[g] < gn[g]]
            return rng.choice(rest) if rest else None

        # le joueur tape d'abord une caisse aperçue (ou sa silhouette, Treasure Sense), sinon au hasard
        hinted = sorted(range(len(boxes)), key=lambda b: -len(boxes[b]["cells"]))[: int(e["hints"])] if not tutorial else [0]

        hole = [None]
        focus = self.p.get("focus", 0.8)

        def player_target():
            for bi, b in enumerate(boxes):
                if not b["found"] and (b["seen"] or bi in hinted):
                    left = [g for g in box_grains[bi] if gr[g] < gn[g]]
                    if left:
                        return rng.choice(left)
            # il creuse un trou au même endroit jusqu'au fond, puis va ailleurs (sur un bloc pas encore sondé)
            g = hole[0]
            if g is not None and gr[g] < gn[g] and rng.random() < focus:
                return g
            for _ in range(30):
                g = rng.choice(grains)
                if gr[g] < gn[g] and block_open[gb[g]] == 0:
                    break
            else:
                g = random_grain()
            hole[0] = g
            return g

        duration = None if tutorial else DIG["baseTime"] + e["time"]
        taps = min(DIG["maxHps"], self.p["taps"])
        workers = self.workers if (e["workers"] and not tutorial) else 0
        events = []  # (temps, ouvrier ?)
        limit = duration if duration else 120
        k = 1
        while k / taps <= limit:
            events.append((k / taps, False))
            k += 1
        if workers:
            k = 0
            while 1 + k / workers <= limit:
                events.append((1 + k / workers, True))
                k += 1
        events.sort()
        t_end = (duration + 0.3) if duration else limit
        for tt, worker in events:
            if all(b["found"] for b in boxes):
                break
            g = random_grain() if worker else player_target()
            if g is None:
                break
            hit(g, worker)
            if all(b["found"] for b in boxes):
                t_end = min(t_end, tt + (0.9 if tutorial else 1.3))
                break
        found = [b["kind"] for b in boxes if b["found"]]
        self.digs += 1
        self.crates_dug += len(found)
        if any(k != "Basic" for k in found):
            self.rare_gift = True
        region = 1 if tutorial else self.regions[-1]
        for kind in found:
            self.bag.append((kind, region))
            self.crates_known.add((kind, region))
        return t_end + 1.0, found  # + 1 s : bouton DIG, écran qui s'ouvre

    # --- caisses ---
    def roll(self, kind, region, e):
        w = {k: v * (1 + LUCK_FACTOR.get(k, 0) * e["luck"]) for k, v in box_weights(kind, region).items()}
        rar = self.rng.choices(list(w), weights=list(w.values()))[0]
        if RANK[rar] < 3 and self.pity + 1 >= PITY - e["pityReduce"]:
            rar = "Epic"
        self.pity = 0 if RANK[rar] >= 3 else self.pity + 1
        pool, r = POOL[region], rar
        while not pool[r] and RANK[r] > 1:
            r = ORDER[RANK[r] - 2]
        k = RANK[rar]
        while not pool[r] and k < 4:
            k += 1
            r = ORDER[k - 1]
        return self.rng.choice(pool[r])

    def grant(self, aid):
        e = self.eff()
        r, ra = ARTIFACTS[aid]
        o = self.artifacts.get(aid)
        if not o:
            self.artifacts[aid] = [1, 0]
            self.research += 2 if ra == "Epic" else 1  # Config.Research.perNewEpic (2026-12-02)
            self.mark(f"1er objet {ra}")
            if ra == "Legendary" and not self.first_leg:
                self.first_leg = True
                self.permits += 1
            if r not in self.collections and all(a in self.artifacts for a in ARTIFACTS if ARTIFACTS[a][0] == r):
                self.collections.add(r)
                self.permits += 1
                self.mark(f"Collection monde {r}")
            return True
        if o[0] < self.max_level(r):
            o[1] += 1
            # Config.LevelNeed : 1, 3, puis niveau + 1
            if o[1] >= (LEVEL_COPIES[o[0] - 1] if o[0] - 1 < len(LEVEL_COPIES) else o[0] + 1):
                o[0] += 1
                o[1] = 0
                self.research += 1
                lv = min(self.artifacts[a][0] if a in self.artifacts else 0 for a in ARTIFACTS if ARTIFACTS[a][0] == r)
                if lv >= MAX_LEVEL and lv > self.world_maxed.get(r, 0):
                    if r not in self.world_maxed:
                        self.mark(f"Monde {r} au max")
                    self.world_maxed[r] = lv
        else:
            # (2026-12-03 : plus vendu tout seul ; il va dans la barre et le joueur le vend au stand Sell, Config.Sell)
            self.earn(self.item_base(aid) * self.income_mult(e) * self.visit_mult(e) * SELL_SECONDS)
        return False

    def arrange(self):
        """Les meilleurs trésors sur les places libres (le joueur range les moins bons quand c'est plein)."""
        best = sorted(self.artifacts, key=self.item_base, reverse=True)[: self.capacity()]
        new = [a for a in best if a not in self.placed]
        self.placed = best
        return len(new)

    # --- tour de musée : foreuses, dépôt, ouverture, pose, récolte, envies ---
    def museum_visit(self):
        P = self.p
        e = self.eff()
        busy = P["travel"] / 2
        self.advance(busy)
        # piles des foreuses → sac
        for d in self.drills:
            while d[2] and len(self.bag) < BAG_MAX:
                self.bag.append(d[2].pop(0))
                self.crates_known.add(self.bag[-1])
            busy = 1.5
            self.advance(busy, in_museum=True)
        # ouvrir les caisses prêtes
        ready = [d for d in self.deposits if d[0] <= self.clock]
        self.deposits = [d for d in self.deposits if d[0] > self.clock]
        new_items = 0
        for _, kind, region in ready:
            new_items += self.grant(self.roll(kind, region, e))
            if e["doubleFind"] and self.rng.random() < e["doubleFind"]:
                new_items += self.grant(self.roll(kind, region, e))
            self.advance(P["per_crate"] * 0.6, in_museum=True)
        # poser les caisses du sac (les plus rares d'abord)
        slots = DEPOSIT_MAX + e["depositSlots"]
        self.bag.sort(key=lambda b: -BOX_ORDER.index(b[0]))
        while self.bag and len(self.deposits) < slots:
            kind, region = self.bag.pop(0)
            self.deposits.append((self.clock + max(1, math.ceil(BOXES[kind]["open"] / (1 + e["openSpeed"]))), kind, region))
            self.advance(P["per_crate"] * 0.4, in_museum=True)
        # poser les nouveaux trésors
        placed_new = self.arrange()
        if placed_new and not e["keeper"]:
            self.advance(P["per_item"] * placed_new, in_museum=True)
        # ramasser l'argent empilé (un tour par étage occupé)
        if self.bank > 0:
            self.advance(P["collect"] * (0.35 if self.magnet else 1) * self.floors_used(), in_museum=True)
            b, self.bank = self.bank, 0.0
            self.earn(b)

    # --- dépenses ---
    def buy_research(self):
        bought = False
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
            self.eff_cache = None
            bought = True
        return bought

    def crate_price(self, kind, region, e):
        ev = sum(w * BASE[r] for r, w in BOXES[kind]["weights"].items()) / sum(BOXES[kind]["weights"].values())
        return round_price(ev * WORLDS[region]["mult"] * self.income_mult(e) * CRATE_FACTOR[kind])

    def shop_backroom(self):
        """Foreuses (dans l'arrière-boutique), monde suivant, aimant, ouvriers : sans détour."""
        # 1re foreuse avant tout (étape « Buy a Drill » du tutoriel, payée par le cadeau du jour 1)
        if not self.drills and self.money >= drill_cost(1, 0, self.prestige):
            self.money -= drill_cost(1, 0, self.prestige)
            self.drills.append([1, self.clock + DRILLS["interval"][0], []])
            self.drill_bought = True
            self.mark("Foreuse 1" + self.suffix())
        # monde suivant dès qu'il est payable
        while True:
            nxt = self.regions[-1] + 1
            W_ = WORLDS.get(nxt)
            if not W_ or self.prestige < W_["prestige"] or self.money < W_["cost"]:
                break
            self.money -= W_["cost"]
            self.regions.append(nxt)
            self.mark(f"Monde {nxt}" + (f" (après P{self.prestige})" if self.prestige else ""))
        if not self.magnet and self.money >= MAGNET_PRICE:
            self.money -= MAGNET_PRICE
            self.magnet = True
            self.mark("Aimant")
        # foreuses (2026-12-02) : chacune s'achète, dans l'ordre, prix fixes ; puis la moins chère des améliorations
        while not self.saving():
            opts = []
            n = len(self.drills)
            if 0 < n < drills_buyable(self.prestige):
                opts.append((drill_cost(n + 1, 0, self.prestige), None))
            for i, d in enumerate(self.drills):
                if d[0] < DRILLS["maxLevel"]:
                    opts.append((drill_cost(i + 1, d[0], self.prestige), d))
            if not opts:
                break
            c, d = min(opts, key=lambda o: o[0])
            if self.money < c:
                break
            self.money -= c
            if d is None:
                self.drills.append([1, self.clock + DRILLS["interval"][0], []])
                self.mark(f"Foreuse {len(self.drills)}" + self.suffix())
            else:
                d[0] += 1
                if d[0] in (3, 10):
                    self.mark(f"Foreuse {self.drills.index(d) + 1} LV{d[0]}" + self.suffix())
        e = self.eff()
        while e["workers"] and self.workers < WORKERS["max"]:
            c = (WORKERS["costs"][self.workers] if WORKERS["costs"]
                 else WORKERS["base"] * WORKERS["growth"] ** self.workers * WORLDS[self.regions[-1]]["mult"])
            if self.money < c:
                break
            self.money -= c
            self.workers += 1
            self.mark("1er ouvrier" + self.suffix())
            if self.workers == WORKERS["max"]:
                self.mark("3 ouvriers" + self.suffix())
        # canapé : améliorer l'installation (pastille jaune, à côté du musée)
        # (2026-12-02 : prix sur le revenu de la partie ; après un prestige, déblocage au prix du 1er niveau)
        if self.setup_locked and self.prestige >= PRACTICE["minPrestige"] and not self.saving():
            c = setup_cost(0, self.prestige)
            if self.money >= c:
                self.money -= c
                self.setup_locked = False
        while not self.setup_locked and self.setup < setup_max(self.prestige) and not self.saving():
            c = setup_cost(self.setup, self.prestige)
            if self.money < c:
                break
            self.money -= c
            self.setup += 1
            if self.setup % 5 == 0 or self.setup == 3:
                self.mark(f"Gaming Lv{self.setup}" + self.suffix())

    def shop_center(self):
        """Stands du centre : améliorations, Crate Shop."""
        e = self.eff()
        while True:
            ups = [k for k in UPGRADES if self.prestige >= UPGRADE_MIN_PRESTIGE.get(k, 0)]
            if not ups:
                break
            if self.saving():
                break
            k = min(ups, key=lambda k: self.up[k])
            c = upgrade_cost(self.up[k], self.prestige)
            if self.money < c:
                break
            self.money -= c
            self.up[k] += 1
            if self.up[k] in (10, 50, 100, 150, 200):
                self.mark(f"Upgrade {k} Lv{self.up[k]}" + self.suffix())
        free = DEPOSIT_MAX + e["depositSlots"] - len(self.deposits) - len(self.bag)
        budget = self.money * self.p["crate_budget"]
        region = self.regions[-1]
        for kind in reversed(BOX_ORDER):
            if (kind, region) not in self.crates_known:
                continue
            price = self.crate_price(kind, region, e)
            while free > 0 and budget >= price and len(self.bag) < BAG_MAX:
                budget -= price
                self.money -= price
                self.bag.append((kind, region))
                free -= 1

    def cheapest_upgrade(self):
        return min((upgrade_cost(self.up[k], self.prestige) for k, u in UPGRADES.items()
                    if self.prestige >= UPGRADE_MIN_PRESTIGE.get(k, 0)), default=math.inf)

    def saving(self):
        """Le prestige se paie avec l'argent en poche : le joueur arrête les petites dépenses quand il en a la
        moitié et que le monde suivant n'est pas plus proche (la notification PRESTIGE! le pousse)."""
        need = prestige_need(self.prestige)
        nxt = WORLDS.get(self.regions[-1] + 1)
        if nxt and self.prestige >= nxt["prestige"] and nxt["cost"] < need:
            # (2026-12-02) monde suivant à moins de 2 h de revenu : le joueur met de côté pour lui plutôt que
            # d'acheter des petites améliorations à prix fixe
            return nxt["cost"] <= self.ips() * 7200 and self.money < nxt["cost"]
        return self.money >= need * 0.5

    def suffix(self):
        return f" (après P{self.prestige})" if self.prestige else ""

    def do_prestige(self):
        self.mark(f"Prestige {self.prestige + 1}")  # revenu noté juste avant la remise à zéro
        refund = sum(NODES[n]["cost"] for n in self.nodes if NODES[n]["permit"])
        self.prestige += 1
        self.permits += refund + PRESTIGE["permits"]
        self.nodes = set()
        self.eff_cache = None
        self.research = PRESTIGE["research"] * self.prestige  # (5, 10, 15… : Config.PrestigeResearch, 2026-12-03)
        # zone gaming : points et installation remis à zéro, installation à racheter (comme dans le jeu, 2026-12-02)
        # 2026-12-03 (soir) : à partir du prestige 2, installation remise au niveau 1, déverrouillée ; points à zéro
        if self.prestige >= 2 and not self.setup_locked:
            self.practice_points, self.setup = 0.0, 1
        else:
            self.practice_points, self.setup, self.setup_locked = 0.0, 1, True
        self.reset_run()

    # --- tutoriel (9 étapes, 2026-12-03) ---
    def tutorial_run(self):
        P = self.p
        self.advance(P["learn"] * 0.3)
        dt, _ = self.dig(tutorial=True)
        self.advance(dt)
        self.advance(P["travel"] / 2 + P["per_crate"])
        kind, region = self.bag.pop(0)
        self.advance(3)  # 1re caisse : 3 s
        self.grant("r1_pad")
        self.tutorial = 3
        self.arrange()
        self.advance(P["per_item"])
        self.tutorial = 4
        self.advance(P["lab_trip"] + P["learn"] * 0.15)
        self.buy_research()
        # 5 Tap the Visitor (3 bulles), 6 cadeau, 7 foreuse, 8 re-creuser, 9 fini (2026-12-03 : plus de canapé
        # ni de « Collect Money » ; l'argent empilé se ramasse en passant devant ses trésors)
        self.tutorial = 5
        self.advance(P["learn"] * 0.2)
        a = self.rng.choice(self.placed) if self.placed else None
        for _ in range(3):
            if a:
                self.earn(MUSEUM["wishReward"] * self.item_base(a) * self.income_mult(self.eff()))
            self.advance(2)
        self.advance(P["collect"])
        self.earn(self.bank)
        self.bank = 0
        self.tutorial = 6
        self.advance(P["shop_trip"] + P["learn"] * 0.1)
        self.claim_daily()
        self.advance(P["shop_trip"])
        self.shop_backroom()
        self.tutorial = 8
        self.advance(P["travel"] / 2 + P["learn"] * 0.15)
        self.tutorial = TUT_DONE
        self.mark("Tutoriel fini")
        self.last_shop = self.t

    def claim_daily(self):
        since = self.clock - self.daily_last
        if since < DAILY_COOLDOWN:
            return False
        self.daily_streak = self.daily_streak + 1 if since <= DAILY_STREAK else 1
        self.daily_last = self.clock
        r = DAILY[(self.daily_streak - 1) % len(DAILY)]
        if r[0] == "money":
            if r[3] and not self.drills:
                amount = max(r[2], math.ceil(DRILLS["first"][0] - self.money))
            else:
                amount = max(r[2], math.floor(self.ips() * 60 * r[1]))
            self.earn(amount)
        elif r[0] == "crate":
            self.bag.append((r[1], self.regions[-1]))
            self.crates_known.add((r[1], self.regions[-1]))
        elif r[0] == "research":
            self.research += r[1]
        elif r[0] == "permits":
            self.permits += r[1]
        return True

    # --- boucle de jeu ---
    def play(self, seconds):
        end = self.t + seconds
        if self.tutorial < TUT_DONE:
            self.tutorial_run()
        P = self.p
        while self.t < end:
            dt, _ = self.dig()
            self.advance(dt)
            self.museum_visit()
            self.shop_backroom()
            if self.buy_research_possible():
                self.advance(P["lab_trip"])
                self.buy_research()
            if self.t - self.last_shop >= P["shop_every"] and (self.money >= self.cheapest_upgrade() or self.p["crate_budget"] > 0):
                self.advance(P["shop_trip"])
                self.shop_center()
                self.last_shop = self.t
            if P["couch_every"] and not self.setup_locked and self.t - self.last_couch >= P["couch_every"]:
                self.advance(P["couch_dur"], on_couch=True)
                self.last_couch = self.t
            if self.money >= prestige_need(self.prestige):
                self.do_prestige()
                self.advance(5)
                self.shop_backroom()
            self.advance(P["idle"] + P["travel"] / 2)

    def buy_research_possible(self):
        return any(n not in self.nodes and all(r in self.nodes for r in d["req"])
                   and (self.permits if d["permit"] else self.research) >= d["cost"] for n, d in NODES.items())

    def session_start(self):
        """Début d'une séance (jeu en plusieurs jours) : cadeau du jour, argent empilé hors ligne."""
        if self.tutorial >= TUT_DONE:
            if self.claim_daily():
                self.advance(self.p["shop_trip"])


def fmt_money(n):
    sfx = ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "UDc", "DDc", "TDc", "QaDc", "QiDc",
           "SxDc", "SpDc", "OcDc", "NoDc", "Vg"]
    k = 0
    while n >= 999.5 and k < len(sfx) - 1:
        n /= 1000
        k += 1
    s = f"{n:.3g}"
    if "e" in s:
        s = f"{n:.0f}"
    return f"${s}{sfx[k]}"


def fmt_h(h):
    m = round(h * 60)
    if m < 60:
        return f"{m} min"
    return f"{m // 60} h {m % 60:02d}"


def fmt_d(sec):
    d = sec / 86400
    return f"J{int(d) + 1}"


def run_active(name, persona, seeds, hours):
    out = []
    for seed in range(seeds):
        pl = Player(persona, seed)
        pl.play(hours * 3600)
        out.append(pl.log)
    return out


def run_days(name, persona, seeds, days, minutes):
    out = []
    for seed in range(seeds):
        pl = Player(persona, 10_000 + seed)
        for d in range(days):
            start = pl.clock
            pl.session_start()
            pl.play(minutes * 60)
            pl.offline(max(0.0, (d + 1) * 86400 - pl.clock))
        out.append(pl.log)
    return out


def summarize(logs, key):
    """key = 1 : temps actif ; key = 2 : temps réel."""
    ev = {}
    for log in logs:
        for what, t, clock, ips in log:
            ev.setdefault(what, []).append((t if key == 1 else clock, ips))
    rows = []
    for what, v in ev.items():
        ts = sorted(x for x, _ in v)
        rows.append(dict(what=what, n=len(v), med=statistics.median(ts), p10=ts[len(ts) // 10],
                         p90=ts[min(len(ts) - 1, len(ts) * 9 // 10)], ips=statistics.median(i for _, i in v)))
    rows.sort(key=lambda r: r["med"])
    return rows


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    seeds = int(args[0]) if args else 12
    hours = float(args[1]) if len(args) > 1 else 12
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    days = int(opts.get("jours", 0))
    result = {"active": {}, "days": {}, "seeds": seeds, "hours": hours}
    for name, persona in PERSONAS.items():
        logs = run_active(name, persona, seeds, hours)
        rows = summarize(logs, 1)
        result["active"][name] = rows
        print(f"--- {name} ({seeds} joueurs, {hours:g} h de jeu d'affilée)")
        for r in rows:
            if r["n"] < seeds / 2:
                continue
            print(f"  {r['what']:<30} {fmt_h(r['med'] / 3600):>8}  [{fmt_h(r['p10'] / 3600)} – {fmt_h(r['p90'] / 3600)}]"
                  f"  {r['n']}/{seeds}  {fmt_money(r['ips'])}/s")
    if days:
        for name, minutes in [("Enfant sur téléphone", 20), ("Joueur moyen", 30), ("Joueur moyen", 60)]:
            label = f"{name}, {minutes} min/jour"
            logs = run_days(name, PERSONAS[name], seeds, days, minutes)
            rows = summarize(logs, 2)
            result["days"][label] = rows
            print(f"--- {label} ({seeds} joueurs, {days} jours)")
            for r in rows:
                if r["n"] < seeds / 2:
                    continue
                print(f"  {r['what']:<30} {fmt_d(r['med']):>5}  [{fmt_d(r['p10'])} – {fmt_d(r['p90'])}]  {r['n']}/{seeds}")
    if "json" in opts:
        Path(opts["json"]).write_text(json.dumps(result, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
