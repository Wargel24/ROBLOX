"""Enchaîne les parties d'un joueur (prestige 1, 2, 3…) et note les temps cumulés + quand le gain de la partie 3 passe 1e21…1e36."""
import statistics, sys
import economy_sim as E, economy_sim_v2 as V
name = sys.argv[1] if len(sys.argv) > 1 else "joueur moyen"
runs = int(sys.argv[2]) if len(sys.argv) > 2 else 8
P = V.P
cum = {}
for seed in range(runs):
    t0 = 0; prev = None
    for k in range(3):
        if prev is None:
            pl = V.Player2(E.PERSONAS[name], seed)
        else:
            pl = V.Player2(E.PERSONAS[name], seed + 100 * k, prestige=k, research=prev.research, nodes=prev.nodes, collections=prev.collections)
            pl.permits = prev.permits + 1
        if k < 2:
            pl.run(10 * 3600, stop_at_prestige=True)
        else:
            marks = [1e21, 1e24, 1e27, 1e30, 1e33, 1e36]
            orig = pl.earn
            def earn(x, pl=pl, marks=marks, orig=orig):
                orig(x)
                while marks and pl.run_earned >= marks[0]:
                    pl.mark(f"gagné 1e{round(__import__('math').log10(marks.pop(0)))}")
            pl.earn = earn
            pl.run(6 * 3600)
        for t, w, *_ in pl.log:
            cum.setdefault(f"P{k + 1} {w}", []).append((t0 + t) / 3600)
        t0 += pl.t
        prev = pl
for k, v in sorted(cum.items(), key=lambda kv: statistics.median(kv[1])):
    v.sort()
    print(f"{k:<32} {statistics.median(v):5.2f} h  [{v[len(v) // 10]:.2f}-{v[len(v) * 9 // 10]:.2f}]  {len(v)}/{runs}")
