"""
Calage v6 (décision de l'auteur 2026-12-03) : prestiges de plus en plus longs, en JEU CONTINU (sans hors ligne),
joueur moyen. Les prestiges 1 à 3 et les mondes 2 à 7 gardent leurs prix (l'auteur les trouve bien) ; on cale
ensuite, dans l'ordre, chaque prix pour que l'étape tombe au temps de jeu total visé :
  monde 8 vers 14 h (milieu de la partie du prestige 3), prestige 4 à 20 h, monde 9 vers 25 h, prestige 5 à 35 h,
  prestige 6 à 60 h (écarts 3 h, 7 h, 10 h, 15 h, 25 h : environ × 1,5 à chaque prestige).
Chaque prix est cherché par dichotomie (échelle log) en repartant de l'état des joueurs à l'étape précédente.

  python -I tools/sim/tune_v6.py [joueurs=4]
Affiche les valeurs à recopier dans Config (Regions[8/9].unlockCost, Prestige.need[4..6]).
"""
import copy
import math
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import economy_sim_v5 as V  # noqa: E402

CHUNK = 1800  # secondes de jeu entre deux vérifications
TARGETS = [("W", 8, 14.0), ("P", 4, 20.0), ("W", 9, 25.0), ("P", 5, 35.0), ("P", 6, 60.0)]
BIG = 1e300


class Hit(Exception):
    pass


def label(kind, n):
    return f"Monde {n}" if kind == "W" else f"Prestige {n}"


def play_until(pl, kind, n, limit_h):
    """Joue en continu jusqu'à l'étape (monde payé / prestige fait). Vrai si atteinte avant limit_h."""
    want = label(kind, n)
    orig_mark, orig_dp = pl.mark, pl.do_prestige

    def mark(what):
        orig_mark(what)
        if kind == "W" and (what == want or what.startswith(want + " ")):
            raise Hit()

    def dp():
        orig_dp()
        if kind == "P" and pl.prestige >= n:
            raise Hit()
    pl.mark, pl.do_prestige = mark, dp
    ok = False
    try:
        while pl.t < limit_h * 3600:
            pl.play(CHUNK)
    except Hit:
        ok = True
    del pl.mark, pl.do_prestige
    return ok


def set_param(kind, n, value):
    if kind == "W":
        V.WORLDS[n]["cost"] = value
    else:
        while len(V.PRESTIGE["need"]) < n:
            V.PRESTIGE["need"].append(BIG)
        V.PRESTIGE["need"][n - 1] = value


def main():
    seeds = int(sys.argv[1]) if len(sys.argv) > 1 else 4
    keep = V.PRESTIGE["need"][:3]
    V.PRESTIGE["need"] = keep + [BIG] * 7
    V.PRESTIGE["step"] = 1e150  # au-delà de la liste : impossible pendant le calage
    for n in (8, 9):
        V.WORLDS[n]["cost"] = BIG
    players = [V.Player(V.PERSONAS["Joueur moyen"], seed) for seed in range(seeds)]
    for pl in players:  # état de départ : prestige 3 fait (prix actuels)
        assert play_until(pl, "P", 3, 30), "prestige 3 pas atteint"
    print(f"Prestige 3   (prix actuel)  obtenu {V.fmt_h(statistics.median(p.t for p in players) / 3600)}", flush=True)
    prev_log = math.log10(keep[2])
    for kind, n, target in TARGETS:
        def reach(value):
            set_param(kind, n, value)
            ts = []
            for pl in players:
                c = copy.deepcopy(pl)
                ts.append(c.t / 3600 if play_until(c, kind, n, target + 8) else math.inf)
            return statistics.median(ts)
        lo, hi = prev_log - 3, prev_log + 25
        for _ in range(14):
            mid = (lo + hi) / 2
            if reach(V.round_price(10 ** mid)) > target:
                hi = mid
            else:
                lo = mid
        value = V.round_price(10 ** lo)
        set_param(kind, n, value)
        got = reach(value)
        nxt = []
        for pl in players:
            c = copy.deepcopy(pl)
            play_until(c, kind, n, target + 8)
            nxt.append(c)
        players = nxt
        prev_log = math.log10(value)
        ips = statistics.median(p.ips() for p in players)
        print(f"{label(kind, n):<12} {V.fmt_money(value):>12}  ({value:.3g})  visé {V.fmt_h(target):>8}"
              f"  obtenu {V.fmt_h(got) if got != math.inf else '∞'}  revenu {V.fmt_money(ips)}/s", flush=True)
    print("need = { " + ", ".join(f"{v:.3g}" for v in V.PRESTIGE["need"] if v < BIG) + " }")


if __name__ == "__main__":
    main()
