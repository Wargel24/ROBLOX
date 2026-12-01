"""Réglage étape par étape (Common = $1), joueur moyen : renvoie les temps médians des étapes.
python tools/sim/search6.py <étape>"""
import itertools, statistics, sys
import economy_sim_v3 as V
V.apply_dollar1()
P = V.PERSONAS["joueur moyen"]


def times(c, n, hours, runs=6):
    for r, v in c.items():
        V.WORLDS[r]["cost"] = v
    V.PRESTIGE["need"][:] = n
    ev = {}
    for seed in range(runs):
        out, _ = V.chain(P, "proposé", seed, hours)
        first = {}
        for w, t in out:
            first.setdefault(w, t)
        for w, t in first.items():
            ev.setdefault(w, []).append(t * 60)
    return {k: statistics.median(v) for k, v in ev.items() if len(v) >= runs / 2}


def show(c, n, hours, keys):
    t = times(c, n, hours)
    print(" ".join(f"{k}={v:.0e}" for k, v in c.items()), "need", " ".join(f"{x:.0e}" for x in n), "|",
          " ".join(f"{k.replace(' (après ', '/').replace(')', '')} {t[k]:.0f}m" if k in t else f"{k} -" for k in keys), flush=True)


stage = sys.argv[1]
if stage == "b":
    for n1, c3, n2 in itertools.product([2.5e4, 3e4], [1e7, 3e7, 1e8], [1e9, 3e9, 1e10]):
        show({2: 1e3, 3: c3, 4: 1e20, 5: 1e30}, [n1, n2, 1e40, 1e50], 1.5,
             ["monde 2", "PRESTIGE 1", "monde 3 (après P1)", "PRESTIGE 2"])
if stage == "c":
    for c3, n2 in itertools.product([2e8, 4e8], [1e11, 1e12, 1e13]):
        show({2: 1e3, 3: c3, 4: 1e30, 5: 1e40}, [2.5e4, n2, 1e50, 1e60], 1.5,
             ["monde 2", "PRESTIGE 1", "monde 3 (après P1)", "PRESTIGE 2"])
if stage == "d":
    for c4, c5, n3 in itertools.product([1e14, 1e15], [1e17, 1e18], [1e20, 1e21, 1e22]):
        show({2: 1e3, 3: 5e8, 4: c4, 5: c5}, [2.5e4, 1e12, n3, 1e60], 3.5,
             ["PRESTIGE 1", "monde 3 (après P1)", "PRESTIGE 2", "monde 4 (après P2)", "monde 5 (après P2)", "PRESTIGE 3"])
if stage == "e":
    for n4, step in itertools.product([1e24, 1e25], [3e3, 1e4, 3e4]):
        V.PRESTIGE["step"] = step
        print(f"step {step:.0e}", end=" ")
        show({2: 1e3, 3: 5e8, 4: 1e15, 5: 1e18}, [2.5e4, 1e12, 1e21, n4], 10,
             ["PRESTIGE 3", "PRESTIGE 4", "PRESTIGE 5", "PRESTIGE 6", "PRESTIGE 7", "PRESTIGE 8"])
if stage == "f":
    for step in [2e3, 3e3]:
        V.PRESTIGE["step"] = step
        print(f"step {step:.0e}", end=" ")
        show({2: 1e3, 3: 5e8, 4: 1e15, 5: 1e18}, [2.5e4, 1e12, 1e21, 1e24], 12,
             ["PRESTIGE 3", "PRESTIGE 4", "PRESTIGE 5", "PRESTIGE 6", "PRESTIGE 7", "PRESTIGE 8", "PRESTIGE 9"])
