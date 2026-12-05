"""
Calage v7 (demande de l'auteur 2026-12-05) : environ $8,7Dc gagnés en tout vers 30 h de jeu continu (joueur moyen).
Constat : depuis le 2026-12-03 au soir le revenu plafonne une fois tous les trésors au max (P1 vers 290B/s dès 4 h,
P2 vers 3,6Qi/s dès 12 h) ; les prestiges tombaient à 8 h 30 et 31 h au lieu de 3 h et 10 h, et le joueur n'avait
gagné que $412Sx à 30 h. On recale, dans l'ordre :
  - P2 à 3 h, P3 à 10 h, monde 8 vers 14 h (temps de la décision du 2026-12-03, mondes 2 à 7 inchangés) ;
  - monde 9 à WORLD9, puis le seuil du P4 pour que le total gagné à 30 h vaille EARNED_30 (aux rythmes de 2026-12-03,
    P4 à 20 h et monde 9 vers 22 h 30, on dépassait $300Dc) ;
  - P5 15 h après le P4, P6 25 h après le P5 (écarts qui grandissent).
Chaque prix est cherché par dichotomie (échelle log) en repartant de l'état des joueurs à l'étape précédente.

  python -I tools/sim/tune_v7.py [joueurs=4]
Affiche les valeurs à recopier dans Config (Prestige.need[2..6], Regions[8/9].unlockCost).
"""
import copy
import math
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import economy_sim_v5 as V  # noqa: E402
from tune_v6 import BIG, label, play_until, set_param  # noqa: E402

# (type, n, but) : "P"/"W" = étape à un temps de jeu total (h) ; "E" = seuil du prestige n pour que le total gagné à
# CHECK_H vaille EARNED_30 ; "G" = prestige n, `but` heures après l'étape précédente
TARGETS = [("P", 2, 3.0), ("P", 3, 10.0), ("W", 8, 14.0), ("E", 4, None), ("G", 5, 15.0), ("G", 6, 25.0)]
CHECK_H, EARNED_30, WORLD9 = 30.0, 8.7e33, 1e33


def med(xs):
    return statistics.median(xs)


def main():
    seeds = int(sys.argv[1]) if len(sys.argv) > 1 else 4
    keep = V.PRESTIGE["need"][:1]
    V.PRESTIGE["need"] = keep + [BIG] * 9
    V.PRESTIGE["step"] = 1e150  # au-delà de la liste : impossible pendant le calage
    V.WORLDS[8]["cost"] = BIG
    V.WORLDS[9]["cost"] = WORLD9
    players = [V.Player(V.PERSONAS["Joueur moyen"], seed) for seed in range(seeds)]
    for pl in players:
        assert play_until(pl, "P", 1, 5), "prestige 1 pas atteint"
    print(f"Prestige 1   (prix actuel)  obtenu {V.fmt_h(med(p.t for p in players) / 3600)}", flush=True)
    prev_log, prev_t = math.log10(keep[0]), med(p.t for p in players) / 3600
    for kind, n, goal in TARGETS:
        step = "P" if kind in ("E", "G") else kind
        target = prev_t + goal if kind == "G" else goal

        def too_slow(value):
            set_param(step, n, value)
            if kind == "E":  # prestige plus cher = plus tard = moins gagné à 30 h
                earned = []
                for pl in players:
                    c = copy.deepcopy(pl)
                    c.play(CHECK_H * 3600 - c.t)
                    earned.append(c.earned)
                return med(earned) < EARNED_30
            ts = []
            for pl in players:
                c = copy.deepcopy(pl)
                ts.append(c.t / 3600 if play_until(c, step, n, target + 8) else math.inf)
            return med(ts) > target
        lo, hi = prev_log - 3, prev_log + 25
        for _ in range(14):
            mid = (lo + hi) / 2
            if too_slow(V.round_price(10 ** mid)):
                hi = mid
            else:
                lo = mid
        value = V.round_price(10 ** lo)
        set_param(step, n, value)
        nxt = []
        for pl in players:
            c = copy.deepcopy(pl)
            play_until(c, step, n, 120)
            nxt.append(c)
        players = nxt
        prev_log, prev_t = math.log10(value), med(p.t for p in players) / 3600
        print(f"{label(step, n):<12} {V.fmt_money(value):>12}  ({value:.3g})"
              f"  {'visé ' + V.fmt_h(target) if target else 'total à 30 h visé ' + V.fmt_money(EARNED_30)}"
              f"  obtenu {V.fmt_h(prev_t)}  total {V.fmt_money(med(p.earned for p in players))}", flush=True)
    print("need = { " + ", ".join(f"{v:.3g}" for v in V.PRESTIGE["need"] if v < BIG) + " }")
    print(f"monde 8 = {V.WORLDS[8]['cost']:.3g}, monde 9 = {V.WORLDS[9]['cost']:.3g}")


if __name__ == "__main__":
    main()
