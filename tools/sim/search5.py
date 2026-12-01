"""Recherche (Common = $1) : prix du monde 2, seuil du prestige 1, objets du monde 2 exigés. python tools/sim/search5.py"""
import itertools, statistics
import economy_sim_v3 as V
V.apply_dollar1()
for c2, n1, finds in itertools.product([300, 600, 1000, 2000], [2e3, 5e3, 1e4, 2e4], [3, 5]):
    V.WORLDS[2]["cost"], V.PRESTIGE["need"][0], V.PRESTIGE["finds"] = c2, n1, finds
    out = {}
    for name, P in V.PERSONAS.items():
        w2, p1 = [], []
        for seed in range(6):
            pl = V.Player(P, "proposé", seed)
            pl.run(3600)
            d = {w: t for t, w, _ in pl.log}
            w2.append(d.get("monde 2", 3600) / 60)
            p1.append(d.get("PRESTIGE 1", 3600) / 60)
        out[name] = (statistics.median(w2), statistics.median(p1))
    print(f"monde2 ${c2:<5.0f} P1 ${n1:<7.0f} finds {finds} | " +
          " | ".join(f"{n.split()[0][:6]} M2 {a:4.1f} P1 {b:4.1f}" for n, (a, b) in out.items()), flush=True)
