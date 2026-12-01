"""Recherche de prix des mondes 3-5 et du prestige 2 (v3). python tools/sim/search4.py"""
import itertools, statistics
import economy_sim_v3 as V
P = V.PERSONAS["joueur moyen"]
res = []
for c3, c4, c5, n2 in itertools.product([1e11, 3e11], [3e13, 1e14], [1e16, 3e16, 1e17], [1e19, 1e20]):
    V.WORLDS[3]["cost"], V.WORLDS[4]["cost"], V.WORLDS[5]["cost"] = c3, c4, c5
    V.PRESTIGE["need"][1] = n2
    ev = {}
    for seed in range(4):
        out, _ = V.chain(P, "proposé", seed, 12)
        first = {}
        for w, t in out:
            first.setdefault(w, t)
        for w, t in first.items():
            ev.setdefault(w, []).append(t)
    get = lambda k: statistics.median(ev[k]) if len(ev.get(k, [])) >= 2 else None
    row = [get("monde 3 (après P1)"), get("monde 4 (après P1)"), get("monde 5 (après P1)"), get("PRESTIGE 2"), get("PRESTIGE 3")]
    res.append(((c3, c4, c5, n2), row))
    print(f"{c3:.0e} {c4:.0e} {c5:.0e} {n2:.0e} | " + " ".join(V.fmt_h(x) if x else "  -  " for x in row), flush=True)
