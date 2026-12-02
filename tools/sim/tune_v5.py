"""
Cale les prix des mondes (Config.Regions[i].unlockCost) et des prestiges (Config.Prestige.need) pour que le
JOUEUR MOYEN atteigne chaque étape au temps de jeu ACTIF visé, en jouant par SÉANCES avec des pauses hors ligne
(le jeu « farme » surtout hors ligne, retour de l'auteur 2026-12-02) : séance de SESSION_MIN minutes, puis
GAP_H heures hors ligne (argent empilé : 4 h au plus à 50 %, foreuses qui remplissent leur pile), cadeau du jour au
début de chaque séance quand il est prêt.

Étapes dans l'ordre du jeu ; chaque prix est cherché par dichotomie (échelle log) en repartant de l'état des joueurs
à l'étape précédente. Prix fixés par l'auteur : monde 2 = $2K, prestige 1 = $25K. Ouvriers : le 1er au cinquième du
prix du monde 3, le 2e au prix du monde 5, le 3e au prix du monde 7.

  python -I tools/sim/tune_v5.py [joueurs=4]
Écrit tools/sim/tune_v5_result.json et affiche les valeurs à recopier dans Config.
"""
import copy
import json
import math
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import economy_sim_v5 as V  # noqa: E402

SESSION_MIN = 30
GAP_H = 6
# Rythme visé (heures de jeu actif, joueur moyen) : 9 mondes en ~28 h (choix de l'auteur 2026-12-02 : 30 h au total),
# puis des prestiges de plus en plus longs. None = prix fixé par l'auteur, seulement mesuré.
TARGETS = [
    ("W", 2, None, 2e3), ("P", 1, None, 2.5e4),
    # calés le 2026-12-02 (séances de 30 min, 6 h hors ligne) ; remettre None pour les recaler
    ("W", 3, 0.75, 3.5e7), ("W", 4, 2.0, 1e12), ("P", 2, 4.0, 9.5e14),
    ("W", 5, 6.5, 1e18), ("W", 6, 9.0, 1.5e20), ("P", 3, 13.0, 3e22),
    ("W", 7, 16.0, 7e24), ("W", 8, 20.0, 1.5e27), ("P", 4, 24.0, 5.5e29),
    ("W", 9, 28.0, None),
    ("P", 5, 31.0, None), ("P", 6, 34.5, None), ("P", 7, 38.5, None), ("P", 8, 43.0, None),
    ("P", 9, 48.0, None), ("P", 10, 54.0, None),
]
BIG = 1e300


class Hit(Exception):
    pass


def label(kind, n):
    return f"Monde {n}" if kind == "W" else f"Prestige {n}"


def play_until(pl, kind, n, limit_h):
    """Joue par séances jusqu'à l'étape (état cohérent : monde payé / prestige fait). Vrai si atteinte."""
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
            pl.session_start()
            pl.play(SESSION_MIN * 60)
            pl.offline(GAP_H * 3600)
    except Hit:
        ok = True
    del pl.mark, pl.do_prestige
    return ok


def set_param(kind, n, value):
    if kind == "W":
        V.WORLDS[n]["cost"] = value
        if n == 3:
            V.WORKERS["costs"][0] = value / 5
        elif n == 5:
            V.WORKERS["costs"][1] = value
        elif n == 7:
            V.WORKERS["costs"][2] = value
    else:
        while len(V.PRESTIGE["need"]) < n:
            V.PRESTIGE["need"].append(BIG)
        V.PRESTIGE["need"][n - 1] = value


def main():
    seeds = int(sys.argv[1]) if len(sys.argv) > 1 else 4
    V.PRESTIGE["need"] = [BIG] * 4
    V.PRESTIGE["step"] = 1e150  # au-delà de la liste : impossible (sinon prestiges en boucle au même prix)
    V.WORKERS["costs"] = [BIG] * 3
    for i in V.WORLDS:
        if i > 1:
            V.WORLDS[i]["cost"] = BIG
    players = [V.Player(V.PERSONAS["Joueur moyen"], seed) for seed in range(seeds)]
    result, prev_log = {}, 2.0
    for kind, n, target, fixed in TARGETS:
        def reach(value):
            set_param(kind, n, value)
            ts = []
            for pl in players:
                c = copy.deepcopy(pl)
                ts.append(c.t / 3600 if play_until(c, kind, n, (target or 60) + 6) else math.inf)
            return statistics.median(ts)
        if fixed is not None:
            value = fixed
        else:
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
            play_until(c, kind, n, (target or 60) + 6)
            nxt.append(c)
        players = nxt
        prev_log = math.log10(value)
        result[label(kind, n)] = dict(value=value, target_h=target, got_h=got)
        print(f"{label(kind, n):<12} {V.fmt_money(value):>12}  ({value:.3g})  visé {V.fmt_h(target) if target else '-':>8}"
              f"  obtenu {V.fmt_h(got) if got != math.inf else '∞'}", flush=True)
    result["workers"] = V.WORKERS["costs"]
    result["need"] = V.PRESTIGE["need"]
    Path(__file__).with_name("tune_v5_result.json").write_text(json.dumps(result, indent=1), encoding="utf-8")
    print("need = { " + ", ".join(f"{v:.3g}" for v in V.PRESTIGE["need"]) + " }")


if __name__ == "__main__":
    main()
