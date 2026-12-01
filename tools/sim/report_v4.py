"""Rapport HTML de la simulation v4 : python tools/sim/report_v4.py [joueurs] → docs/simulations/rythme-v4.html"""
import html
import math
import statistics
import sys
from pathlib import Path

import economy_sim_v4 as V

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs/simulations/rythme-v4.html"
SEEDS = int(sys.argv[1]) if len(sys.argv) > 1 else 20
HOURS, DAYS = 14, 30
CAL = [("Enfant sur téléphone", 20), ("Joueur moyen", 30), ("Joueur moyen", 60)]
SHORT = {"Enfant sur téléphone": "Enfant (téléphone)", "Joueur moyen": "Joueur moyen", "Joueur actif (PC)": "Joueur actif (PC)"}

# Rythme demandé par l'auteur (2026-12-01, soir), joueur moyen, en minutes : les 5 mondes et le prestige 3 en 8 h,
# le prestige 4 en 12 h ; foreuses et canapé au max vers le prestige 3 ; 1er ouvrier au début du monde 3
TARGET = {"Monde 3 (après P1)": None, "1er ouvrier (après P1)": None, "Monde 5 (après P2)": 480,
          "4 foreuses Legendary (après P2)": 480, "Canapé au max": 480, "Prestige 3": 480, "Prestige 4": 720}
# Règles d'avant (simulation v4 du même jour, 20 joueurs moyens, rapport précédent)
BEFORE = {"Monde 2": "9 min", "Prestige 1": "15 min", "Monde 3 (après P1)": "40 min", "Prestige 2": "1 h 13",
          "Monde 4 (après P2)": "2 h 17", "Monde 5 (après P2)": "4 h 47", "Prestige 3": "8 h 20", "Prestige 4": "après 14 h",
          "4 foreuses Legendary (après P2)": "1 h 32", "Canapé au max": "1 h 33", "1er ouvrier (après P1)": "jamais avant P2",
          "1er ouvrier (après P2)": "5 h 21"}

# Relevé de tools/sim (variantes, joueur moyen, 8 joueurs, 12 h) : voir l'appel en bas de ce fichier
SENS_OLD = [
    ("Règles actuelles", ["15 min", "44 min", "1 h 21", "2 h 20", "4 h 48", "8 h 19", "—"]),
    ("Améliorations du stand à +10 % (au lieu de +5 %)", ["14 min", "36 min", "56 min", "1 h 22", "2 h 05", "3 h 00", "4 h 02"]),
    ("Sans Crate Shop", ["16 min", "51 min", "1 h 25", "2 h 32", "5 h 09", "8 h 52", "—"]),
    ("Crate Shop : moitié de l'argent", ["16 min", "42 min", "1 h 16", "2 h 20", "4 h 49", "8 h 22", "—"]),
    ("Jamais sur le canapé", ["15 min", "43 min", "1 h 21", "2 h 21", "4 h 52", "8 h 34", "—"]),
    ("Aucune envie de visiteur servie", ["17 min", "52 min", "1 h 35", "2 h 36", "5 h 32", "9 h 48", "—"]),
    ("Coups au hasard (jamais le même trou)", ["16 min", "43 min", "1 h 20", "2 h 20", "4 h 53", "8 h 29", "—"]),
]
SENS_COLS = ["P1", "Monde 3", "P2", "Monde 4", "Monde 5", "P3", "P4"]


def summarize(logs):
    ev = {}
    for log in logs:
        for what, t, clock, ips in log:
            ev.setdefault(what, []).append((t, clock, ips))
    out = {}
    for what, v in ev.items():
        ts = sorted(x[0] for x in v)
        cs = sorted(x[1] for x in v)
        out[what] = dict(n=len(v), med=statistics.median(ts), p10=ts[len(ts) // 10],
                         p90=ts[min(len(ts) - 1, len(ts) * 9 // 10)], day=statistics.median(cs),
                         d10=cs[len(cs) // 10], d90=cs[min(len(cs) - 1, len(cs) * 9 // 10)],
                         ips=statistics.median(x[2] for x in v))
    return out


def fmt_t(sec):
    m = round(sec / 60)
    if m < 1:
        return "< 1 min"
    if m < 60:
        return f"{m} min"
    return f"{m // 60} h {m % 60:02d}"


def day(sec):
    return int(sec // 86400) + 1


print("simulation…", flush=True)
ACT = {name: summarize(V.run_active(name, p, SEEDS, HOURS)) for name, p in V.PERSONAS.items()}
CALR = {(n, m): summarize(V.run_days(n, V.PERSONAS[n], SEEDS, DAYS, m)) for n, m in CAL}

ROWS = [
    ("Tutoriel fini", "Tutoriel fini (11 étapes, 1re foreuse payée par le cadeau)"),
    ("1er objet Rare", "Premier trésor Rare"),
    ("Monde 2", "Monde 2 · Console Forest ($2K)"),
    ("1er objet Epic", "Premier trésor Epic"),
    ("Aimant", "Aimant ($5K)"),
    ("Prestige 1", "Prestige 1 ($20K gagnés)"),
    ("1er objet Legendary", "Premier trésor Legendary"),
    ("Collection monde 2", "Collection monde 2 complète"),
    ("Monde 3 (après P1)", "Monde 3 · Tech Quarry ($100M)"),
    ("1er ouvrier (après P1)", "1er ouvrier ($20M, dès le monde 3)"),
    ("Collection monde 3", "Collection monde 3 complète"),
    ("Prestige 2", "Prestige 2 ($10T gagnés)"),
    ("Monde 4 (après P2)", "Monde 4 · Gamer Town ($20Qa)"),
    ("Collection monde 4", "Collection monde 4 complète"),
    ("Monde 5 (après P2)", "Monde 5 · Legend Volcano ($20Qi)"),
    ("3 ouvriers (après P2)", "3e ouvrier ($20Qi)"),
    ("Collection monde 5", "Collection monde 5 complète"),
    ("4 foreuses Legendary (après P2)", "4 foreuses Legendary"),
    ("Canapé au max", "Canapé au max (Golden Setup, $3Sx)"),
    ("Prestige 3", "Prestige 3 ($20Sx gagnés)"),
    ("Prestige 4", "Prestige 4 ($40Sp gagnés)"),
]
KIND = {"Prestige": "p", "Monde": "w", "Collection": "c", "4 foreuses": "d", "Canapé": "d", "1er ouvrier": "d", "3 ouvriers": "d"}
MONEY = [10 ** k for k in range(3, 25, 3)]


def kind(key):
    for k, v in KIND.items():
        if key.startswith(k):
            return v
    return ""


def cell(r, n_total):
    if not r or r["n"] < n_total / 2:
        return '<td class="na">pas en 14 h</td>'
    rng = f'{fmt_t(r["p10"])} – {fmt_t(r["p90"])}'
    part = "" if r["n"] == n_total else f' <span class="part">{r["n"]}/{n_total}</span>'
    return f'<td><b>{fmt_t(r["med"])}</b>{part}<small>{rng}</small></td>'


def active_table():
    names = list(V.PERSONAS)
    h = ['<table class="grid"><thead><tr><th>Étape</th>' + "".join(f"<th>{SHORT[n]}</th>" for n in names) + "</tr></thead><tbody>"]
    for key, label in ROWS:
        h.append(f'<tr class="k-{kind(key)}"><th scope="row">{html.escape(label)}</th>'
                 + "".join(cell(ACT[n].get(key), SEEDS) for n in names) + "</tr>")
    h.append("</tbody></table>")
    return "".join(h)


def money_table():
    names = list(V.PERSONAS)
    h = ['<table class="grid money"><thead><tr><th>Argent gagné au total</th>'
         + "".join(f"<th>{SHORT[n]}</th>" for n in names) + "</tr></thead><tbody>"]
    for m in MONEY:
        key = f"$ gagné {V.fmt_money(m)}"
        h.append(f'<tr><th scope="row">{V.fmt_money(m)}</th>' + "".join(cell(ACT[n].get(key), SEEDS) for n in names) + "</tr>")
    h.append("</tbody></table>")
    return "".join(h)


def income_table():
    names = list(V.PERSONAS)
    h = ['<table class="grid"><thead><tr><th>Revenu au moment du prestige</th>'
         + "".join(f"<th>{SHORT[n]}</th>" for n in names) + "</tr></thead><tbody>"]
    for k in range(1, 5):
        key = f"Prestige {k}"
        tds = []
        for n in names:
            r = ACT[n].get(key)
            tds.append(f'<td><b>{V.fmt_money(r["ips"])}/s</b></td>' if r and r["n"] >= SEEDS / 2 else '<td class="na">—</td>')
        h.append(f'<tr><th scope="row">{key}</th>{"".join(tds)}</tr>')
    h.append("</tbody></table>")
    return "".join(h)


CAL_ROWS = [("Prestige 1", "Prestige 1"), ("Monde 3 (après P1)", "Monde 3"), ("Prestige 2", "Prestige 2"),
            ("Monde 4 (après P2)", "Monde 4"), ("Monde 5 (après P2)", "Monde 5"), ("Prestige 3", "Prestige 3"),
            ("Prestige 4", "Prestige 4"), ("Prestige 5", "Prestige 5"), ("Prestige 6", "Prestige 6"),
            ("Prestige 7", "Prestige 7")]


def cal_table():
    h = ['<table class="grid"><thead><tr><th>Étape</th>'
         + "".join(f"<th>{SHORT[n]}<br><span class=\"sub\">{m} min par jour</span></th>" for n, m in CAL) + "</tr></thead><tbody>"]
    for key, label in CAL_ROWS:
        tds = []
        for c in CAL:
            r = CALR[c].get(key)
            if not r or r["n"] < SEEDS / 2:
                tds.append('<td class="na">après 30 jours</td>')
                continue
            spread = "" if day(r["d10"]) == day(r["d90"]) else f'jours {day(r["d10"])} à {day(r["d90"])} · '
            tds.append(f'<td><b>jour {day(r["day"])}</b><small>{spread}{fmt_t(r["med"])} de jeu</small></td>')
        h.append(f'<tr class="k-{kind(key)}"><th scope="row">{label}</th>{"".join(tds)}</tr>')
    h.append("</tbody></table>")
    return "".join(h)


def target_table():
    r = ACT["Joueur moyen"]
    h = ['<table class="grid tgt"><thead><tr><th>Joueur moyen</th><th>Avant</th><th>Maintenant</th><th>Demandé</th></tr></thead><tbody>']
    keys = ["Monde 2", "Prestige 1", "Monde 3 (après P1)", "1er ouvrier (après P1)", "Prestige 2", "Monde 4 (après P2)",
            "Monde 5 (après P2)", "4 foreuses Legendary (après P2)", "Canapé au max", "Prestige 3", "Prestige 4"]
    names = dict(ROWS)
    for key in keys:
        got = r.get(key)
        now = fmt_t(got["med"]) if got and got["n"] >= SEEDS / 2 else "après 14 h"
        want = TARGET.get(key, "—")
        if key in ("Monde 3 (après P1)", "1er ouvrier (après P1)"):
            want = "ensemble"
        elif isinstance(want, int):
            ok = got and got["n"] >= SEEDS / 2 and got["med"] / 60 <= want * 1.08
            want = f'<span class="pill {"ok" if ok else "warn"}">≈ {fmt_t(want * 60)}</span>'
        h.append(f'<tr><th scope="row">{names.get(key, key).split(" (")[0].split(" · ")[0]}</th><td>{BEFORE.get(key, "—")}</td>'
                 f'<td><b>{now}</b></td><td>{want}</td></tr>')
    h.append("</tbody></table>")
    return "".join(h)


def sens_table():
    h = ['<table class="grid sens"><thead><tr><th>Variante (joueur moyen, 8 joueurs)</th>'
         + "".join(f"<th>{c}</th>" for c in SENS_COLS) + "</tr></thead><tbody>"]
    for i, (label, vals) in enumerate(SENS):
        h.append(f'<tr class="{"hl" if i == 1 else ""}"><th scope="row">{html.escape(label)}</th>'
                 + "".join(f'<td>{v}</td>' for v in vals) + "</tr>")
    h.append("</tbody></table>")
    return "".join(h)


def timeline():
    """Frise sur une échelle logarithmique de 2 min à 12 h : mondes et prestiges, médiane de chaque profil."""
    W, H, L, R = 760, 270, 128, 24
    lanes = list(V.PERSONAS)
    t0, t1 = 2 * 60, 12 * 3600
    x = lambda s: L + (W - L - R) * (math.log(max(s, t0)) - math.log(t0)) / (math.log(t1) - math.log(t0))
    out = [f'<svg viewBox="0 0 {W} {H}" role="img" aria-label="Frise des mondes et prestiges par profil">']
    for s, lab in [(120, "2 min"), (300, "5 min"), (900, "15 min"), (1800, "30 min"), (3600, "1 h"), (7200, "2 h"),
                   (4 * 3600, "4 h"), (8 * 3600, "8 h"), (12 * 3600, "12 h")]:
        out.append(f'<line x1="{x(s):.1f}" x2="{x(s):.1f}" y1="22" y2="{H - 24}" class="gridline"/>'
                   f'<text x="{x(s):.1f}" y="{H - 8}" class="tick" text-anchor="middle">{lab}</text>')
    marks = [("Monde 2", "M2", "w"), ("Prestige 1", "P1", "p"), ("Monde 3 (après P1)", "M3", "w"), ("Prestige 2", "P2", "p"),
             ("Monde 4 (après P2)", "M4", "w"), ("Monde 5 (après P2)", "M5", "w"), ("Prestige 3", "P3", "p"),
             ("Prestige 4", "P4", "p")]
    for i, n in enumerate(lanes):
        y = 58 + i * 70
        out.append(f'<text x="0" y="{y + 4}" class="lane">{SHORT[n]}</text>'
                   f'<line x1="{L}" x2="{W - R}" y1="{y}" y2="{y}" class="laneline"/>')
        k = 0
        for key, lab, kd in marks:
            r = ACT[n].get(key)
            if not r or r["n"] < SEEDS / 2:
                continue
            cx = x(r["med"])
            above = k % 2 == 0
            k += 1
            ty = y - 13 if above else y + 22
            if kd == "p":
                out.append(f'<rect x="{cx - 6:.1f}" y="{y - 6}" width="12" height="12" transform="rotate(45 {cx:.1f} {y})" class="mk-p"/>')
            else:
                out.append(f'<circle cx="{cx:.1f}" cy="{y}" r="5.5" class="mk-w"/>')
            out.append(f'<text x="{cx:.1f}" y="{ty}" text-anchor="middle" class="ml ml-{kd}">{lab}</text>')
    out.append("</svg>")
    return "".join(out)


mid = ACT["Joueur moyen"]
gap = mid["Prestige 3"]["med"] - mid["Collection monde 5"]["med"]

page = f"""<title>Rythme de Dig It! (simulation v4)</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Space+Grotesk:wght@500;700&family=Inter:wght@400;500;600&family=JetBrains+Mono:wght@500&display=swap">
<style>
/* Rapport d'équilibrage : une colonne de lecture, tableaux larges qui défilent seuls ; couleurs des raretés du jeu */
:root {{
  --bg: #f5f7fa; --panel: #ffffff; --fg: #18202b; --muted: #5d6877; --line: #dde3ea;
  --gold: #b97900; --gold-soft: #fff1cf; --world: #1478d4; --world-soft: #e2f0ff; --coll: #8a3fd6;
  --ok: #2c8a2c; --ok-soft: #e3f5e1; --warn: #a86800; --warn-soft: #fff0d4; --bad: #c0392b; --bad-soft: #fde5e2;
  --display: "Space Grotesk", "Segoe UI", system-ui, sans-serif;
  --body: "Inter", "Segoe UI", system-ui, sans-serif;
  --mono: "JetBrains Mono", ui-monospace, Consolas, monospace;
}}
@media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{
  --bg: #11161d; --panel: #18202a; --fg: #e6ebf1; --muted: #98a3b1; --line: #2a3542;
  --gold: #ffc23d; --gold-soft: #3a2d0c; --world: #5aaeff; --world-soft: #122a44; --coll: #c391ff;
  --ok: #7fd37f; --ok-soft: #173119; --warn: #ffc15a; --warn-soft: #3a2a0c; --bad: #ff8a7c; --bad-soft: #3d1b17;
  color-scheme: dark }} }}
:root[data-theme="dark"] {{
  --bg: #11161d; --panel: #18202a; --fg: #e6ebf1; --muted: #98a3b1; --line: #2a3542;
  --gold: #ffc23d; --gold-soft: #3a2d0c; --world: #5aaeff; --world-soft: #122a44; --coll: #c391ff;
  --ok: #7fd37f; --ok-soft: #173119; --warn: #ffc15a; --warn-soft: #3a2a0c; --bad: #ff8a7c; --bad-soft: #3d1b17;
  color-scheme: dark }}
body {{ background: var(--bg); color: var(--fg); font: 15px/1.6 var(--body); }}
.wrap {{ max-width: 980px; margin: 0 auto; padding-block: 40px 64px;
  padding-left: max(16px, env(safe-area-inset-left, 0px)); padding-right: max(16px, env(safe-area-inset-right, 0px));
  display: grid; gap: 40px; }}
h1, h2 {{ font-family: var(--display); text-wrap: balance; margin: 0; }}
h1 {{ font-size: clamp(1.9rem, 4vw, 2.6rem); line-height: 1.1; }}
h2 {{ font-size: 1.35rem; }}
p {{ margin: 0; max-width: 68ch; }}
.eyebrow {{ font: 600 .75rem/1 var(--body); letter-spacing: .12em; text-transform: uppercase; color: var(--muted); }}
header {{ display: grid; gap: 14px; }}
section {{ display: grid; gap: 14px; min-width: 0; }}
.lead {{ font-size: 1.05rem; color: var(--muted); }}
.verdict {{ background: var(--panel); border: 1px solid var(--line); border-left: 4px solid var(--bad); border-radius: 6px;
  padding: 18px 20px; display: grid; gap: 10px; }}
.verdict b {{ color: var(--fg); }}
.scroll {{ overflow-x: auto; min-width: 0; border: 1px solid var(--line); border-radius: 6px; background: var(--panel); }}
table.grid {{ border-collapse: collapse; width: 100%; font-variant-numeric: tabular-nums; }}
.grid th, .grid td {{ padding: 9px 14px; text-align: left; border-bottom: 1px solid var(--line); vertical-align: top; }}
.grid thead th {{ font: 600 .78rem/1.3 var(--body); color: var(--muted); letter-spacing: .04em; white-space: nowrap; }}
.grid tbody th {{ font-weight: 500; min-width: 15em; }}
.grid tbody tr:last-child > * {{ border-bottom: 0; }}
.grid td b {{ font-family: var(--mono); font-weight: 500; white-space: nowrap; }}
.grid td small {{ display: block; color: var(--muted); font-size: .78rem; white-space: nowrap; }}
.grid td.na {{ color: var(--muted); font-style: italic; }}
.part {{ font-size: .72rem; color: var(--warn); }}
.sub {{ font-weight: 400; letter-spacing: 0; text-transform: none; }}
tr.k-p > th::before, tr.k-w > th::before, tr.k-c > th::before {{ content: ""; display: inline-block; width: 9px; height: 9px;
  margin-right: 8px; vertical-align: 1px; }}
tr.k-p > th::before {{ background: var(--gold); transform: rotate(45deg); }}
tr.k-w > th::before {{ background: var(--world); border-radius: 50%; }}
tr.k-c > th::before {{ background: var(--coll); border-radius: 2px; }}
tr.k-d > th::before {{ content: ""; display: inline-block; width: 9px; height: 9px; margin-right: 8px; vertical-align: 1px;
  background: var(--ok); border-radius: 2px; }}
.legend .ld::before {{ background: var(--ok); border-radius: 2px; }}
.verdict.ok {{ border-left-color: var(--ok); }}
tr.k-p {{ background: var(--gold-soft); }}
.sens td {{ font-family: var(--mono); font-size: .85rem; white-space: nowrap; }}
.sens tr.hl {{ background: var(--ok-soft); }}
.pill {{ font: 600 .8rem/1 var(--mono); padding: 4px 8px; border-radius: 99px; }}
.pill.ok {{ background: var(--ok-soft); color: var(--ok); }}
.pill.warn {{ background: var(--warn-soft); color: var(--warn); }}
.pill.bad {{ background: var(--bad-soft); color: var(--bad); }}
.two {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 24px; align-items: start; }}
.two > * {{ min-width: 0; }}
ul.notes {{ margin: 0; padding-left: 1.2em; display: grid; gap: 10px; max-width: 72ch; }}
.chart {{ background: var(--panel); border: 1px solid var(--line); border-radius: 6px; padding: 12px; overflow-x: auto; }}
.chart svg {{ min-width: 640px; width: 100%; height: auto; display: block; }}
.gridline {{ stroke: var(--line); stroke-width: 1; }}
.laneline {{ stroke: var(--muted); stroke-width: 1.5; opacity: .45; }}
.tick {{ fill: var(--muted); font: 11px var(--body); }}
.lane {{ fill: var(--fg); font: 600 12px var(--body); }}
.mk-p {{ fill: var(--gold); }}
.mk-w {{ fill: var(--world); }}
.ml {{ font: 600 11px var(--mono); }}
.ml-p {{ fill: var(--gold); }}
.ml-w {{ fill: var(--world); }}
.legend {{ display: flex; flex-wrap: wrap; gap: 18px; font-size: .85rem; color: var(--muted); }}
.legend span::before {{ content: ""; display: inline-block; width: 10px; height: 10px; margin-right: 6px; vertical-align: -1px; }}
.legend .lp::before {{ background: var(--gold); transform: rotate(45deg); }}
.legend .lw::before {{ background: var(--world); border-radius: 50%; }}
.legend .lc::before {{ background: var(--coll); border-radius: 2px; }}
code {{ font-family: var(--mono); font-size: .85em; }}
footer {{ color: var(--muted); font-size: .85rem; display: grid; gap: 8px; }}
</style>
<div class="wrap">
<header>
  <span class="eyebrow">Dig It! Treasure Museum · équilibrage · 1er décembre 2026 (nouveaux prix)</span>
  <h1>Combien de temps pour chaque prestige ?</h1>
  <p class="lead">{SEEDS} joueurs simulés par profil, avec les nouvelles règles : améliorations du stand à +10 %, More Visitors
  seulement après le prestige 1, prestige 1 à $20K, monde 3 à $100M, ouvriers débloqués par le monde 3, foreuses et canapé
  plus chers, prix des mondes 4 et 5 et des prestiges recalés. Temps donnés en médiane, avec l'écart entre le
  10<sup>e</sup> et le 90<sup>e</sup> joueur sur 100.</p>
</header>

<div class="verdict ok">
  <p><b>Joueur moyen : les 5 mondes et le prestige 3 en {fmt_t(mid["Prestige 3"]["med"])}, le prestige 4 à {fmt_t(mid["Prestige 4"]["med"]) if "Prestige 4" in mid else "plus de 12 h"}</b>
  (demandé : 8 h et 12 h). Le monde 5 arrive à {fmt_t(mid["Monde 5 (après P2)"]["med"])}, les 4 foreuses Legendary à
  {fmt_t(mid["4 foreuses Legendary (après P2)"]["med"]) if "4 foreuses Legendary (après P2)" in mid else "—"} et le canapé au max à
  {fmt_t(mid["Canapé au max"]["med"]) if "Canapé au max" in mid else "—"}, juste avant le prestige 3.
  Le 1er ouvrier arrive avec le monde 3, à {fmt_t(mid["1er ouvrier (après P1)"]["med"])}.</p>
  <p>Le début reste rapide (prestige 1 à {fmt_t(mid["Prestige 1"]["med"])}). Le milieu est plus dur : {fmt_t(mid["Monde 5 (après P2)"]["med"] - mid["Monde 4 (après P2)"]["med"])}
  entre le monde 4 et le monde 5, puis {fmt_t(mid["Prestige 3"]["med"] - mid["Monde 5 (après P2)"]["med"])} jusqu'au prestige 3,
  pendant lesquels les foreuses, le canapé et les ouvriers restent à acheter.</p>
</div>

<section>
  <h2>Mondes et prestiges en un coup d'œil</h2>
  <div class="chart">{timeline()}</div>
  <div class="legend"><span class="lw">monde débloqué (M2 à M5)</span><span class="lp">prestige</span><span>échelle de temps logarithmique, jeu d'affilée</span></div>
</section>

<section>
  <h2>Jeu d'affilée : les étapes</h2>
  <p>Temps de jeu cumulé, sans pause, depuis l'arrivée dans le jeu. Après un prestige, les mondes, les foreuses et les ouvriers sont
  rachetés : on montre ici la première fois que chacun est atteint. Après le prestige 3, tout se rachète en quelques minutes.</p>
  <div class="legend"><span class="lw">monde</span><span class="lp">prestige</span><span class="lc">collection</span><span class="ld">foreuses, canapé, ouvriers</span></div>
  <div class="scroll">{active_table()}</div>
</section>

<section class="two">
  <div style="display:grid;gap:14px;min-width:0">
    <h2>Paliers d'argent</h2>
    <p>Argent gagné depuis le début (il compte aussi pour le classement « Top Money »).</p>
    <div class="scroll">{money_table()}</div>
  </div>
  <div style="display:grid;gap:14px;min-width:0">
    <h2>Revenu à chaque prestige</h2>
    <p>Revenu par seconde juste avant la remise à zéro.</p>
    <div class="scroll">{income_table()}</div>
  </div>
</section>

<section>
  <h2>Avant et maintenant</h2>
  <p>Joueur moyen, jeu d'affilée. « Avant » : règles du début de soirée (améliorations à +5 %, prix d'origine).</p>
  <div class="scroll">{target_table()}</div>
</section>

<section>
  <h2>En jouant un peu chaque jour</h2>
  <p>Même simulation, en séances quotidiennes. Entre deux séances, l'argent du musée s'accumule (4 h au plus, à 50 %) et attend dans
  la fenêtre « Welcome back! » ; ici le joueur prend toujours COLLECT, sans le x2 en Robux. Les foreuses remplissent leur pile de
  6 caisses et le cadeau du jour est pris à l'arrivée.</p>
  <div class="scroll">{cal_table()}</div>
  <p>Le hors-ligne pèse lourd : pour un enfant qui joue 20 minutes, les 2 heures de revenu gagnées hors ligne valent
  6 fois sa séance. Il atteint le prestige 3 après {fmt_t(CALR[("Enfant sur téléphone", 20)]["Prestige 3"]["med"])} de jeu en tout,
  contre {fmt_t(ACT["Enfant sur téléphone"]["Prestige 3"]["med"])} d'affilée. Le x2 à 15 Robux double ce gain à chaque retour.</p>
</section>

<section>
  <h2>À retenir</h2>
  <ul class="notes">
    <li><b>Le cadeau du jour 1 paie toujours la 1re foreuse</b> ($1 200) : le joueur dépasse $1K de gains avant la fin du tutoriel.</li>
    <li><b>More Visitors après le prestige 1</b> rend la 2e partie nettement plus rapide que la 1re : c'est la nouveauté qu'apporte le prestige, avec l'étage en plus.</li>
    <li><b>Les mondes 4 et 5 ne s'ouvrent qu'après le prestige 2</b> : le prestige 2 ($10T) arrive bien avant d'avoir $20Qa.</li>
    <li><b>Les prix des foreuses, du canapé et des ouvriers sont fixes.</b> Ils occupent la partie entre le prestige 2 et le prestige 3 ; après le prestige 3, ils se rachètent en quelques minutes.</li>
    <li><b>La fouille compte surtout au début</b> ; ensuite l'argent vient des niveaux des trésors, des améliorations, des foreuses et du Crate Shop. Juste après un prestige, les mondes 3 à 5 sont durs à creuser (arbre remis à zéro) : les ouvriers aident désormais dès le monde 3.</li>
  </ul>
</section>

<footer>
  <p><b>Méthode.</b> Simulateur <code>tools/sim/economy_sim_v4.py</code> (rapport : <code>tools/sim/report_v4.py</code>) : il relit les mondes,
  les objets et l'arbre de recherche dans <code>Config.luau</code> et rejoue les règles des services (fouille grain par grain, tirages des caisses,
  pity, niveaux, argent empilé, envies, foreuses, canapé, cadeau, hors-ligne, prestige). Profils : un enfant sur téléphone (3,5 coups/s, lent entre deux actions),
  un joueur moyen (5,5 coups/s), un joueur actif sur PC (9 coups/s). Chacun dépense dès qu'il peut (monde suivant, foreuses, aimant,
  améliorations, ouvriers, canapé, une part de l'argent au Crate Shop) et passe son prestige dès qu'il est possible.</p>
  <p><b>Limites.</b> Les temps de déplacement, d'ouverture des caisses et d'hésitation sont estimés, pas mesurés sur de vrais joueurs ;
  le tutoriel est modélisé étape par étape avec un temps d'hésitation fixe. Pas d'achat en Robux, pas de jeu à plusieurs, pas de pause AFK sur le canapé.
  Un joueur qui ne passe pas son prestige dès que possible ira plus lentement.</p>
</footer>
</div>
"""
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(page, encoding="utf-8")
print(OUT)

# Variantes (tableau « Ce qui change le rythme ») : relevé fait avec
#   for variant in [améliorations 1.10, crate_budget 0 / 0.5, couch_every 0, wish 0, focus 0]:
#       V.run_active("m", V.PERSONAS["Joueur moyen"], 8, 12)  (après importlib.reload(V) et la modification)
