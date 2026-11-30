"""Partie 2 (après le 1er prestige) : vise monde 3 à 1T vers 10 min, monde 4 vers 25, monde 5 vers 40, prestige 2 vers 60."""
import itertools, statistics
import economy_sim as E, economy_sim_v2 as V
P = V.P
P["rarity"] = {"Common": 6, "Rare": 30, "Epic": 150, "Legendary": 900}
P["level_mult"] = 1.25
P["upgrades"]["ticket"].update(value=1.2, base=50, growth=4.0)
P["upgrades"]["flow"].update(visitors=1.15, base=200, growth=5.2)
def setw(r, m, c):
    P["worlds"][r].update(mult=m, cost=c); E.REGIONS[r]["mult"] = m; E.REGIONS[r]["cost"] = c
setw(2, 3, 5e4)
# partie 1 de référence (garde arbre et recherche)
P["prestige_need"] = [1e8, 1e300]
firsts = []
for seed in range(6):
    pl = V.Player2(E.PERSONAS["joueur moyen"], seed); pl.run(90 * 60, stop_at_prestige=True); firsts.append(pl)
res = []
for pm, m3, m4, m5, c4, c5, need2 in (x for x in itertools.product([1000, 3000, 10000], [1e2, 1e3, 1e4], [1e3, 1e4], [1e3, 1e4], [1e15, 1e18], [1e18, 1e21], [1e21, 1e24]) if x[5] > x[4] and x[6] > x[5]):
    P["prestige_mult"] = pm
    setw(3, 3 * m3, 1e12); setw(4, 3 * m3 * m4, c4); setw(5, 3 * m3 * m4 * m5, c5)
    P["prestige_need"] = [1e8, need2]
    ev = {}
    for seed, a in enumerate(firsts):
        pl = V.Player2(E.PERSONAS["joueur moyen"], 1000 + seed, prestige=1, research=a.research, nodes=a.nodes, collections=a.collections)
        pl.permits = a.permits + 1
        pl.run(150 * 60, stop_at_prestige=True)
        d = {w: t / 60 for t, w, *_ in pl.log}
        for k in ("monde 3", "monde 4", "monde 5", "PRESTIGE 2 possible"):
            ev.setdefault(k, []).append(d.get(k, 999))
    m = {k: statistics.median(v) for k, v in ev.items()}
    score = (m["monde 3"] - 10) ** 2 + ((m["monde 4"] - 25) / 1.5) ** 2 + ((m["monde 5"] - 40) / 2) ** 2 + ((m["PRESTIGE 2 possible"] - 60) / 3) ** 2
    res.append((round(score, 1), pm, m3, m4, m5, c4, c5, need2, {k: round(v, 1) for k, v in m.items()}))
for r in sorted(res, key=lambda r: r[0])[:8]:
    print(r)
