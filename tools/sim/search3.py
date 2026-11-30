"""Partie 2 lente : cibles (temps depuis le début de la partie 2, joueur moyen) :
monde 3 ~55 min, monde 4 ~2h25, monde 5 ~4h25, prestige 2 ~6h."""
import itertools, statistics, sys
import economy_sim as E, economy_sim_v2 as V
P = V.P
def setw(r, m, c):
    P["worlds"][r].update(mult=m, cost=c); E.REGIONS[r]["mult"] = m; E.REGIONS[r]["cost"] = c
firsts = []
for seed in range(6):
    pl = V.Player2(E.PERSONAS["joueur moyen"], seed); pl.run(90 * 60, stop_at_prestige=True); firsts.append(pl)
T = {"monde 3": 55, "monde 4": 145, "monde 5": 265, "PRESTIGE 2 possible": 360}
res = []
for pm, m3, m4, m5 in itertools.product([500, 700], [100, 300], [20, 50, 100], [10, 30, 100]):
    P["prestige_mult"] = pm
    setw(3, 2 * m3, 1e12); setw(4, 2 * m3 * m4, 1e15); setw(5, 2 * m3 * m4 * m5, 1e18)
    P["prestige_need"] = [1e8, 1e21]
    ev = {}
    for seed, a in enumerate(firsts):
        pl = V.Player2(E.PERSONAS["joueur moyen"], 1000 + seed, prestige=1, research=a.research, nodes=a.nodes, collections=a.collections)
        pl.permits = a.permits + 1
        pl.run(8 * 3600, stop_at_prestige=True)
        d = {w: t / 60 for t, w, *_ in pl.log}
        for k in T:
            ev.setdefault(k, []).append(d.get(k, 999))
    m = {k: statistics.median(v) for k, v in ev.items()}
    score = sum(((m[k] - T[k]) / T[k]) ** 2 for k in T)
    res.append((round(score, 3), pm, m3, m4, m5, {k: round(v) for k, v in m.items()}))
    print(res[-1], flush=True)
print("BEST")
for r in sorted(res, key=lambda r: r[0])[:6]:
    print(r)
