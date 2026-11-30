"""Réglage rapide : moments clés (médianes [10 %-90 %]) pour chaque profil, parties 1 et 2.
python tools/sim/tune.py [parties]"""
import statistics
import sys

import economy_sim as E
import economy_sim_v2 as V


def events(players):
    out = {}
    for pl in players:
        for t, what, *_ in pl.log:
            out.setdefault(what, []).append(t)
    return out


def summary(runs=16, horizon1=3600, horizon2=5400):
    for name, persona in E.PERSONAS.items():
        p1 = []
        for seed in range(runs):
            pl = V.Player2(persona, seed)
            pl.run(horizon1, stop_at_prestige=True)
            p1.append(pl)
        p2 = []
        for seed, a in enumerate(p1):
            pl = V.Player2(persona, 1000 + seed, prestige=1, research=a.research, nodes=a.nodes, collections=a.collections)
            pl.permits = a.permits + 1
            pl.run(horizon2, stop_at_prestige=True)
            p2.append(pl)
        print(f"--- {name}")
        for tag, ps in (("partie 1", p1), ("partie 2", p2)):
            for what, ts in sorted(events(ps).items(), key=lambda kv: statistics.median(kv[1])):
                ts.sort()
                print(f"    {tag} | {what:<20} {statistics.median(ts) / 60:5.1f} min "
                      f"[{ts[len(ts) // 10] / 60:.0f}-{ts[len(ts) * 9 // 10] / 60:.0f}] {len(ts)}/{runs}")


if __name__ == "__main__":
    summary(runs=int(sys.argv[1]) if len(sys.argv) > 1 else 16)
