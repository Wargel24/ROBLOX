"""
Simulateur de la NOUVELLE économie (proposition « incrémental »), même fouille et mêmes box que
economy_sim.py (règles actuelles du code), mais :
  - valeurs des objets × très grands multiplicateurs de monde ;
  - un doublon multiplie la valeur (× LEVEL_MULT par niveau) au lieu d'ajouter +50 % ;
  - améliorations achetées avec l'argent (stand Upgrades), prix qui grimpent en géométrique ;
  - prestige : demande un montant gagné dans la partie, donne un multiplicateur permanent.
Toutes les valeurs à régler sont dans P (elles iront dans Config).
Lancer : python tools/sim/economy_sim_v2.py
"""
import math
import statistics

import economy_sim as E

P = dict(
    rarity={"Common": 8, "Rare": 40, "Epic": 200, "Legendary": 1200},
    level_mult=1.25,  # valeur × 1,25 par niveau (niveau 5 = × 2,4)
    sell_seconds=20,  # un doublon d'un objet au max se vend 20 s de son revenu
    worlds={  # mult de valeur, prix de déblocage, prestiges requis
        1: dict(mult=1, cost=0, prestige=0),
        2: dict(mult=2, cost=5e4, prestige=0),  # 50K vers 5 min
        3: dict(mult=2e2, cost=1e12, prestige=1),  # 1 Trillion
        4: dict(mult=2e4, cost=1e15, prestige=1),  # 1 Quadrillion
        5: dict(mult=2e6, cost=1e18, prestige=1),  # 1 Quintillion
    },
    upgrades={  # stand Upgrades : effet par niveau, prix = base × growth^niveau
        "ticket": dict(name="Ticket Price", value=1.2, base=50, growth=5.5),  # valeur × 1,2
        "flow": dict(name="More Visitors", visitors=1.15, base=200, growth=7.0),  # visiteurs × 1,15
    },
    prestige_need=[1e8, 1e21, 1e24, 1e28],  # gagné dans la partie : 100M, 1 Sextillion, 1 Septillion, 10 Octillion
    prestige_step=1e3,  # prestiges 3, 4, 5… : × 1 000 à chaque fois (1 Septillion, 1 Octillion…)
    prestige_mult=600,  # × 600 de revenu par prestige (cumulé : 600^p)
)

E.REGIONS[3] = dict(layers=(2, 3), hp=3, count=(3, 4), weights={"Basic": 48, "Rare": 33, "Epic": 15, "Legendary": 4})
E.REGIONS[4] = dict(layers=(3, 3), hp=3.5, count=(3, 5), weights={"Basic": 36, "Rare": 35, "Epic": 21, "Legendary": 8})
E.REGIONS[5] = dict(layers=(3, 4), hp=4, count=(3, 5), weights={"Basic": 0, "Rare": 40, "Epic": 35, "Legendary": 25})
# Répartition voulue par l'auteur (Config.Artifacts, commentaires) : les objets sans modèle 3D sont ajoutés
# ici en objets fictifs pour que le calcul suive la répartition prévue.
PLANNED = {
    1: {"Common": 5, "Rare": 2, "Epic": 1, "Legendary": 0},
    2: {"Common": 5, "Rare": 1, "Epic": 1, "Legendary": 1},
    3: {"Common": 3, "Rare": 3, "Epic": 3, "Legendary": 1},
    4: {"Common": 5, "Rare": 3, "Epic": 2, "Legendary": 2},
    5: {"Common": 0, "Rare": 2, "Epic": 2, "Legendary": 4},
}
for r, want in PLANNED.items():
    for ra, n in want.items():
        have = sum(1 for rr, rar in E.ARTIFACTS.values() if rr == r and rar == ra)
        for i in range(have, n):
            E.ARTIFACTS[f"fictif_r{r}_{ra}_{i}"] = (r, ra)
for r in E.REGIONS:
    E.REGIONS[r]["mult"] = P["worlds"][r]["mult"]
    E.REGIONS[r]["cost"] = P["worlds"][r]["cost"]
    E.POOL[r] = {k: [i for i, (rr, ra) in E.ARTIFACTS.items() if rr == r and ra == k] for k in E.RARITY}


def prestige_need(p):
    """Gain de la partie demandé pour le prestige n° p + 1 ; au-delà de la liste : × prestige_step à chaque fois."""
    lst = P["prestige_need"]
    return lst[p] if p < len(lst) else lst[-1] * P["prestige_step"] ** (p - len(lst) + 1)


class Player2(E.Player):
    def __init__(self, persona, seed, prestige=0, research=0, nodes=None, collections=None):
        super().__init__(persona, seed)
        self.prestige = prestige
        self.research = research
        self.nodes = set(nodes or ())
        self.collections = set(collections or ())
        self.up = {k: 0 for k in P["upgrades"]}
        self.run_earned = 0.0

    def earn(self, x):
        super().earn(x)
        self.run_earned += x

    def eff(self):
        e = super().eff()
        e["visitorMult"] = (1 + e["visitorMult"]) * P["upgrades"]["flow"]["visitors"] ** self.up["flow"] - 1
        return e

    def income_mult(self, e):
        return (super().income_mult(e) * P["upgrades"]["ticket"]["value"] ** self.up["ticket"]
                * P["prestige_mult"] ** self.prestige)

    def value(self, aid, e):
        r, ra = E.ARTIFACTS[aid]
        lvl = self.artifacts[aid][0]
        return P["rarity"][ra] * P["worlds"][r]["mult"] * P["level_mult"] ** (lvl - 1) * self.income_mult(e)

    def grant(self, aid):
        o = self.artifacts.get(aid)
        if o and o[0] >= E.MAX_LEVEL:
            e = self.eff()
            self.earn(self.value(aid, e) / (E.MUSEUM["interval"] / (1 + e["visitorMult"])) * P["sell_seconds"])
            o[1] += 1
            return
        n_before = len(self.collections)
        super().grant(aid)
        if len(self.collections) == n_before:
            return

    def up_cost(self, k):
        u = P["upgrades"][k]
        return u["base"] * u["growth"] ** self.up[k]

    def shop(self):
        # arbre de recherche (même logique), sans les achats d'argent de la v1
        money, regions = self.money, set(self.regions)
        self.money = -1e300
        super().shop()
        self.money = money
        self.regions = regions
        # monde suivant dès que possible
        nxt = max(self.regions) + 1
        w = P["worlds"].get(nxt)
        if w and self.prestige >= w["prestige"] and self.money >= w["cost"]:
            self.money -= w["cost"]
            self.regions.add(nxt)
            self.region = nxt
            self.mark(f"monde {nxt}")
        # ouvriers : prix de la v1 × mult du monde
        e = self.eff()
        wc = E.WORKERS["base"] * E.WORKERS["growth"] ** self.workers * P["worlds"][max(self.regions)]["mult"]
        if e["workers"] and self.workers < E.WORKERS["max"] and self.money >= wc:
            self.money -= wc
            self.workers += 1
        # améliorations : la moins chère d'abord (le bouton vert), en gardant de quoi payer le monde suivant ?
        # Non : un enfant achète ce qui est vert.
        while True:
            k = min(P["upgrades"], key=self.up_cost)
            if self.money < self.up_cost(k):
                break
            self.money -= self.up_cost(k)
            self.up[k] += 1

    def run(self, horizon, stop_at_prestige=False):
        snaps = {}
        cps = [60, 120, 180, 300, 420, 600, 900, 1200, 1500, 1800, 2100, 2400, 3000, 3600, 5400, 7200, 10800]
        while self.t < horizon:
            dig_t, _ = self.dig()
            self.advance(dig_t, 0.0)
            self.advance(self.p["overhead"], 0.5)
            self.museum_visit()
            self.shop()
            if self.p["idle"]:
                self.advance(self.p["idle"], 1.0)
            if self.prestige_at is None and self.run_earned >= prestige_need(self.prestige) and 2 in self.regions \
                    and self.finds2() >= E.PRESTIGE_FINDS:
                self.prestige_at = self.t
                self.mark(f"PRESTIGE {self.prestige + 1}")
                if stop_at_prestige:
                    break
            while cps and self.t >= cps[0]:
                e = self.eff()
                snaps[cps.pop(0)] = dict(money=self.money, earned=self.run_earned, ips=self.income_per_s(e),
                                         region=max(self.regions), ticket=self.up["ticket"], flow=self.up["flow"],
                                         items=len(self.artifacts))
        return snaps


def fmt(n):
    sfx = ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "UDc", "DDc", "TDc"]
    if n < 1000:
        return f"{n:.0f}"
    k = min(int(math.log10(n) // 3), len(sfx) - 1)
    return f"{n / 10 ** (3 * k):.3g}{sfx[k]}"


def report(name, players, snaps):
    print(f"\n=== {name} === ({len(players)} parties)")
    events = {}
    for pl in players:
        for t, what, money, ips in pl.log:
            events.setdefault(what, []).append((t, ips))
    for what, lst in sorted(events.items(), key=lambda kv: statistics.median(t for t, _ in kv[1])):
        if len(lst) >= len(players) / 2:
            ts = sorted(t for t, _ in lst)
            print(f"  {what:<18} à {statistics.median(ts) / 60:6.1f} min  (10 %–90 % : {ts[len(ts) // 10] / 60:.1f}–"
                  f"{ts[len(ts) * 9 // 10] / 60:.1f} min ; {len(lst)}/{len(players)} parties)")
    print(f"  {'temps':>6} | {'argent':>8} | {'gagné':>8} | {'revenu/s':>8} | monde | Ticket | Visitors | objets")
    for cp in sorted(snaps[0]):
        col = [s[cp] for s in snaps if cp in s]
        if len(col) < len(snaps) / 2:
            continue
        med = lambda k: statistics.median(c[k] for c in col)
        print(f"  {cp / 60:>4.0f}mn | {fmt(med('money')):>8} | {fmt(med('earned')):>8} | {fmt(med('ips')):>8} | "
              f"{med('region'):>5.0f} | {med('ticket'):>6.0f} | {med('flow'):>8.0f} | {med('items'):>6.0f}")


def main(runs=30):
    for name, persona in E.PERSONAS.items():
        players, snaps = [], []
        for seed in range(runs):
            pl = Player2(persona, seed)
            snaps.append(pl.run(2 * 3600, stop_at_prestige=False))
            players.append(pl)
        report(f"PARTIE 1 — {name}", players, snaps)
        # Partie 2 : après le 1er prestige (garde arbre, recherche, collections)
        players2, snaps2 = [], []
        for seed, p1 in zip(range(runs), players):
            pl = Player2(persona, 1000 + seed, prestige=1, research=p1.research, nodes=p1.nodes, collections=p1.collections)
            pl.permits = p1.permits + 1
            snaps2.append(pl.run(3 * 3600))
            players2.append(pl)
        report(f"PARTIE 2 (après 1 prestige) — {name}", players2, snaps2)


if __name__ == "__main__":
    main()
