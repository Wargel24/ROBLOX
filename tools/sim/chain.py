"""Enchaîne les parties (prestige dès que possible) jusqu'à 10 h de jeu actif ; temps cumulés des paliers.
python tools/sim/chain.py [profil] [parties] [heures]"""
import statistics, sys
import economy_sim as E, economy_sim_v2 as V

def chain(persona, seed, hours):
    t0, prev, out = 0.0, None, []
    while t0 < hours * 3600:
        k = prev.prestige + 1 if prev else 0
        pl = V.Player2(persona, seed + 100 * k, prestige=k,
                       research=prev.research if prev else 0, nodes=prev.nodes if prev else None,
                       collections=prev.collections if prev else None)
        if prev:
            pl.permits = prev.permits + 1
        pl.run(hours * 3600 - t0, stop_at_prestige=True)
        out += [(f"{w}" if w.startswith("PRESTIGE") else f"P{k + 1} {w}", (t0 + t) / 3600) for t, w, *_ in pl.log]
        t0 += pl.t
        if pl.prestige_at is None:
            break
        prev = pl
    return out

if __name__ == "__main__":
    name = sys.argv[1] if len(sys.argv) > 1 else "joueur moyen"
    runs = int(sys.argv[2]) if len(sys.argv) > 2 else 10
    hours = float(sys.argv[3]) if len(sys.argv) > 3 else 10
    ev = {}
    for seed in range(runs):
        for w, t in chain(E.PERSONAS[name], seed, hours):
            ev.setdefault(w, []).append(t)
    print(f"--- {name} ({runs} joueurs, {hours} h)")
    for w, v in sorted(ev.items(), key=lambda kv: statistics.median(kv[1])):
        if w.endswith("monde 2") and not w.startswith("P1"):
            continue
        v.sort()
        print(f"  {w:<22} {statistics.median(v):5.2f} h  [{v[len(v) // 10]:.2f}-{v[len(v) * 9 // 10]:.2f}]  {len(v)}/{runs}")
