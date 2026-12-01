"""Étapes (temps cumulé + revenu/s médians) avec Common = $1. python tools/sim/milestones.py [parties] [heures]"""
import statistics, sys
import economy_sim_v3 as V

V.apply_dollar1()
if "--visitor1" in sys.argv:
    V.apply_visitor1()
    sys.argv.remove("--visitor1")
for a in list(sys.argv):
    if a.startswith("--p2="):  # --p2=1.5 : prestige v2, × 1,5 visiteurs par prestige
        V.apply_prestige_v2(float(a[5:]))
        sys.argv.remove(a)


def fmt(n):
    sfx = ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]
    k = 0
    while n >= 1000 and k < len(sfx) - 1:
        n /= 1000
        k += 1
    return f"{n:.3g}{sfx[k]}"


runs = int(sys.argv[1]) if len(sys.argv) > 1 else 10
hours = float(sys.argv[2]) if len(sys.argv) > 2 else 14
for name, persona in V.PERSONAS.items():
    ev = {}
    for seed in range(runs):
        t0, prev, seen = 0.0, None, set()
        while t0 < hours * 3600:
            pl = V.Player(persona, "proposé", seed * 1000 + (prev.prestige + 1 if prev else 0), keep=prev)
            first = pl.t
            pl.run(hours * 3600 - t0)
            k = pl.prestige
            for t, what, ips in pl.log:
                if k >= 3 and not what.startswith("PRESTIGE"):
                    continue  # après le 2e prestige, les mondes défilent en quelques minutes
                label = what if what.startswith(("PRESTIGE", "collection")) or k == 0 else f"{what} (après P{k})"
                if label in seen:
                    continue
                seen.add(label)
                ev.setdefault(label, []).append(((t0 + t) / 3600, ips))
            t0 += pl.t
            if not pl.done:
                break
            prev = pl
    print(f"--- {name}")
    for w, v in sorted(ev.items(), key=lambda kv: statistics.median(t for t, _ in kv[1])):
        if len(v) < runs / 2:
            continue
        print(f"  {w:<22} {V.fmt_h(statistics.median(t for t, _ in v)):>8}   ${fmt(statistics.median(i for _, i in v))}/s")
