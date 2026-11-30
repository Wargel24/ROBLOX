"""Recherche de réglages : vise monde 2 (prix 50K) vers 5 min et prestige (100M gagnés) vers 35 min, joueur moyen."""
import itertools, statistics
import economy_sim as E, economy_sim_v2 as V
P = V.P
base = {"Common": 1, "Rare": 5, "Epic": 25, "Legendary": 150}
res = []
for scale, w2, lvl, tg, tv in itertools.product([4, 5, 7], [2, 3, 5], [1.15, 1.25], [3.0, 3.5, 4.0], [1.15, 1.2]):
    P["rarity"] = {k: v * scale for k, v in base.items()}
    P["level_mult"] = lvl
    P["upgrades"]["ticket"].update(value=tv, base=50, growth=tg)
    P["upgrades"]["flow"].update(visitors=1.15, base=200, growth=tg * 1.3)
    P["worlds"][2].update(mult=w2, cost=5e4)
    E.REGIONS[2]["mult"] = w2; E.REGIONS[2]["cost"] = 5e4
    P["prestige_need"] = [1e8, 1e30]
    t2, tp = [], []
    for seed in range(10):
        pl = V.Player2(E.PERSONAS["joueur moyen"], seed)
        pl.run(90 * 60, stop_at_prestige=True)
        d = {w: t for t, w, *_ in pl.log}
        t2.append(d.get("monde 2", 1e9)); tp.append(d.get("PRESTIGE 1 possible", 1e9))
    a, b = statistics.median(t2) / 60, statistics.median(tp) / 60
    res.append(((a - 5) ** 2 + ((b - 35) / 2) ** 2, scale, w2, lvl, tg, tv, round(a, 1), round(b, 1)))
for r in sorted(res)[:12]:
    print(r)
