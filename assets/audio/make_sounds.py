"""Sons du jeu, fabriqués par synthèse (aucun son téléchargé).

Une seule famille de timbres pour que tout sonne « du même jeu » :
marimba (bois chaud) + clochettes (glockenspiel) + souffles doux, tous dans la
gamme pentatonique de do majeur (aucune note ne peut sonner faux avec une autre).
Pas d'aigus agressifs (filtre passe-bas), petite réverbération commune.

Sortie :
  out/<nom>.wav        un fichier par son (écoute)
  out/sprite.wav       tous les sons à la suite (un seul envoi sur Roblox)
  out/sprite.json      début / durée de chaque son dans sprite.wav
  out/listen.html      page d'écoute (sons intégrés)

  python -I assets/audio/make_sounds.py

Quelques sons viennent du « Calm Sounds Pack » de l'auteur (copies dans calm/, voir `calm()`).
"""
import base64
import json
import os
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
rng = np.random.default_rng(7)

# Gamme pentatonique de do majeur
NOTE = {}
for octave in range(2, 9):
    for name, semi in (("C", 0), ("D", 2), ("E", 4), ("G", 7), ("A", 9)):
        NOTE[f"{name}{octave}"] = 440.0 * 2 ** ((semi - 9) / 12 + (octave - 4))
NOTE["B5"] = 987.77


def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def lowpass(x, hz, order=2):
    return sosfilt(butter(order, hz, "low", fs=SR, output="sos"), x)


def highpass(x, hz, order=2):
    return sosfilt(butter(order, hz, "high", fs=SR, output="sos"), x)


def bandpass(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def attack(x, ms=3):
    n = min(len(x), int(SR * ms / 1000))
    x = x.copy()
    x[:n] *= np.linspace(0, 1, n)
    return x


def place(buf, x, at):
    i = int(at * SR)
    end = min(len(buf), i + len(x))
    buf[i:end] += x[: end - i]


def canvas(dur):
    return np.zeros(int(dur * SR))


# --- Timbres ---------------------------------------------------------------

def marimba(f, dur=0.6, decay=5.0, bright=1.0):
    """Bois chaud : fondamentale + partiels 4x et 9.9x qui s'éteignent vite."""
    t = t_axis(dur)
    x = np.sin(2 * np.pi * f * t) * np.exp(-decay * t)
    x += 0.35 * bright * np.sin(2 * np.pi * f * 3.93 * t) * np.exp(-decay * 4 * t)
    x += 0.10 * bright * np.sin(2 * np.pi * f * 9.9 * t) * np.exp(-decay * 12 * t)
    return attack(x, 2)


def bell(f, dur=1.0, decay=4.0):
    """Clochette (glockenspiel) : partiels inharmoniques, longue tenue douce."""
    t = t_axis(dur)
    x = np.sin(2 * np.pi * f * t) * np.exp(-decay * t)
    x += 0.25 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-decay * 2.5 * t)
    x += 0.08 * np.sin(2 * np.pi * f * 5.40 * t) * np.exp(-decay * 5 * t)
    return attack(x, 1.5)


def pad(freqs, dur, swell=0.4, release=0.8):
    """Nappe douce (accord) : dents de scie désaccordées très filtrées."""
    t = t_axis(dur)
    x = np.zeros_like(t)
    for f in freqs:
        for det in (-0.004, 0.0, 0.005):
            ph = 2 * np.pi * f * (1 + det) * t + rng.uniform(0, 6.28)
            x += sum(np.sin(k * ph) / k for k in range(1, 7))
    x = lowpass(x, 1800, 2)
    env = np.minimum(1, t / swell) * np.minimum(1, np.maximum(0, (dur - t) / release))
    return x * env / (len(freqs) * 3)


def noise(dur):
    return rng.standard_normal(int(dur * SR))


def whoosh(dur=0.32, lo=300, hi=2400, rise=True):
    """Souffle filtré qui monte (ou descend)."""
    n = noise(dur)
    t = t_axis(dur)
    out = np.zeros_like(n)
    steps = 24
    for k in range(steps):
        a, b = k * len(n) // steps, (k + 1) * len(n) // steps
        p = k / (steps - 1)
        c = lo * (hi / lo) ** (p if rise else 1 - p)
        seg = bandpass(n, c * 0.7, min(c * 1.4, SR / 2 - 100))
        out[a:b] = seg[a:b]
    env = np.sin(np.pi * t / dur) ** 2
    return out * env * 0.6


def thump(f0=120, f1=55, dur=0.16):
    """Coup sourd (glissement de hauteur vers le grave)."""
    t = t_axis(dur)
    f = f1 + (f0 - f1) * np.exp(-t * 30)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return attack(np.sin(ph) * np.exp(-t * 22), 1)


def sparkle(start_note=5, count=5, gap=0.045, vol=0.25, up=True):
    """Petites clochettes aiguës en cascade (pentatonique)."""
    names = [n for n in NOTE if n[-1].isdigit() and int(n[-1]) >= start_note and n != "B5"]
    names = sorted(names, key=lambda n: NOTE[n])[: count + 2]
    if not up:
        names = names[::-1]
    buf = canvas(gap * count + 0.8)
    for i in range(count):
        place(buf, bell(NOTE[names[i]] * 2, 0.6, 7) * vol * (0.7 + 0.3 * rng.random()), i * gap)
    return buf


# --- Mise en forme commune -------------------------------------------------

_IR = None


def reverb(x, mix=0.14):
    global _IR
    if _IR is None:
        t = t_axis(0.9)
        ir = rng.standard_normal(len(t)) * np.exp(-t * 6)
        _IR = lowpass(ir, 3500) / 20
    wet = fftconvolve(x, _IR)[: len(x)]
    return x * (1 - mix) + wet * mix * 6


def finish(x, peak=0.7, verb=0.14, tail=0.25):
    x = np.concatenate([x, np.zeros(int(tail * SR))])
    x = lowpass(x, 9000, 2)  # rien de strident
    x = highpass(x, 40, 2)
    if verb:
        x = reverb(x, verb)
    # coupe le silence final, petit fondu
    thresh = np.max(np.abs(x)) * 0.002
    last = np.nonzero(np.abs(x) > thresh)[0]
    x = x[: (last[-1] + 1 if len(last) else len(x))]
    f = min(len(x), int(0.02 * SR))
    x[-f:] *= np.linspace(1, 0, f)
    return x / (np.max(np.abs(x)) + 1e-9) * peak


# --- Les sons --------------------------------------------------------------

def s_ui():  # appui sur un bouton : petite bulle « pop »
    t = t_axis(0.09)
    f = 520 + 500 * np.exp(-t * 60)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 45)
    x += 0.3 * marimba(NOTE["G5"], 0.09, 40)[: len(x)]
    return finish(attack(x, 1), 0.55, 0.05)


def s_open():  # ouverture d'un menu / entrée dans un stand
    b = canvas(0.45)
    place(b, whoosh(0.22, 500, 2600) * 0.35, 0)
    place(b, marimba(NOTE["E5"], 0.3, 9) * 0.5, 0.10)
    place(b, marimba(NOTE["A5"], 0.3, 9) * 0.5, 0.16)
    return finish(b, 0.6, 0.1)


def s_tick():  # roulette, compteurs : petit « toc » de bois
    x = marimba(NOTE["C7"], 0.05, 70, 0.4)
    return finish(x, 0.5, 0.03, 0.02)


def s_dig(seed):  # coup de pioche : terre qui s'effrite
    r = np.random.default_rng(seed)
    b = canvas(0.26)
    place(b, thump(130 + seed * 12, 55, 0.18) * 0.9, 0)
    t = t_axis(0.16)
    crunch = lowpass(r.standard_normal(len(t)), 1400 + seed * 200, 2) * np.exp(-t * 28)
    place(b, attack(crunch, 1) * 0.9, 0.003)
    for _ in range(7):  # petits cailloux
        g = bandpass(r.standard_normal(int(0.012 * SR)), 900, 3200) * np.hanning(int(0.012 * SR))
        place(b, g * r.uniform(0.15, 0.35), r.uniform(0.02, 0.16))
    return finish(b, 0.75, 0.04, 0.05)


def s_coin():  # argent ramassé : « ding-ding » léger
    b = canvas(0.6)
    place(b, bell(NOTE["B5"], 0.12, 20) * 0.6, 0)
    place(b, bell(NOTE["E6"] * 1.0, 0.6, 7) * 0.8, 0.065)
    return finish(b, 0.55, 0.08)


def s_place():  # objet posé : « tok » boisé + petite étincelle
    b = canvas(0.6)
    place(b, thump(180, 80, 0.12) * 0.7, 0)
    place(b, marimba(NOTE["C4"], 0.25, 18) * 0.8, 0)
    place(b, bell(NOTE["G6"], 0.5, 8) * 0.18, 0.06)
    return finish(b, 0.7, 0.1)


def s_success():  # achat réussi, réclamation : petit arpège qui monte
    b = canvas(0.8)
    for i, n in enumerate(("C5", "E5", "G5")):
        place(b, marimba(NOTE[n], 0.5, 6) * 0.7, i * 0.06)
    place(b, bell(NOTE["C6"], 0.7, 5) * 0.35, 0.12)
    return finish(b, 0.65, 0.14)


def s_buy():  # dépense : pièces + accord joyeux
    b = canvas(0.9)
    place(b, bell(NOTE["B5"], 0.1, 25) * 0.4, 0)
    place(b, bell(NOTE["E6"], 0.15, 18) * 0.4, 0.05)
    for i, n in enumerate(("G4", "C5", "E5", "G5")):
        place(b, marimba(NOTE[n], 0.6, 5) * 0.55, 0.1 + i * 0.04)
    return finish(b, 0.65, 0.14)


def s_levelup():  # amélioration / nœud de recherche : montée rapide
    b = canvas(1.0)
    seq = ("C5", "D5", "E5", "G5", "A5", "C6")
    for i, n in enumerate(seq):
        place(b, marimba(NOTE[n], 0.4, 7) * 0.55, i * 0.045)
        place(b, bell(NOTE[n] * 2, 0.4, 9) * 0.12, i * 0.045)
    place(b, bell(NOTE["C6"], 0.9, 3.5) * 0.4, len(seq) * 0.045)
    return finish(b, 0.68, 0.16)


def s_notify():  # notification : deux clochettes douces
    b = canvas(1.0)
    place(b, bell(NOTE["E6"], 0.8, 5) * 0.5, 0)
    place(b, bell(NOTE["C6"], 0.9, 4) * 0.55, 0.13)
    return finish(b, 0.5, 0.18)


def s_unlock():  # cadenas qui s'ouvre
    b = canvas(0.9)
    clk = bandpass(noise(0.03), 2500, 6000) * np.exp(-t_axis(0.03) * 120)
    place(b, clk * 0.5, 0)
    place(b, thump(400, 200, 0.05) * 0.3, 0.0)
    place(b, bell(NOTE["G5"], 0.6, 5) * 0.45, 0.07)
    place(b, bell(NOTE["C6"], 0.8, 4) * 0.5, 0.15)
    return finish(b, 0.62, 0.15)


def s_whoosh():  # téléportation, ascenseur
    b = canvas(0.7)
    place(b, whoosh(0.42, 250, 3000) * 0.6, 0)
    place(b, sparkle(6, 4, 0.05, 0.25), 0.22)
    return finish(b, 0.55, 0.15)


def s_lucky():  # coup chanceux : cascade de clochettes
    return finish(sparkle(5, 8, 0.035, 0.5), 0.55, 0.15)


def s_found():  # caisse trouvée dans la fouille
    b = canvas(1.0)
    place(b, thump(200, 90, 0.12) * 0.5, 0)
    for i, n in enumerate(("G4", "C5", "E5", "G5", "C6")):
        place(b, marimba(NOTE[n], 0.5, 6) * 0.6, 0.03 + i * 0.05)
    place(b, sparkle(6, 4, 0.04, 0.3), 0.25)
    return finish(b, 0.7, 0.16)


def s_reveal(rank):  # objet révélé, de plus en plus riche selon la rareté
    if rank == 1:  # Common
        b = canvas(0.8)
        place(b, marimba(NOTE["C5"], 0.5, 6) * 0.7, 0)
        place(b, marimba(NOTE["G5"], 0.6, 5) * 0.7, 0.08)
        return finish(b, 0.62, 0.15)
    if rank == 2:  # Rare
        b = canvas(1.1)
        for i, n in enumerate(("C5", "E5", "G5", "C6")):
            place(b, marimba(NOTE[n], 0.6, 5) * 0.6, i * 0.07)
        place(b, bell(NOTE["E6"], 0.9, 3.5) * 0.35, 0.28)
        place(b, sparkle(6, 3, 0.05, 0.2), 0.35)
        return finish(b, 0.68, 0.18)
    if rank == 3:  # Epic
        b = canvas(1.8)
        place(b, pad((NOTE["C4"], NOTE["G4"], NOTE["E5"]), 1.5, 0.08, 1.0) * 0.5, 0)
        for i, n in enumerate(("C5", "E5", "G5", "C6", "E6")):
            place(b, marimba(NOTE[n], 0.6, 5) * 0.55, i * 0.065)
            place(b, bell(NOTE[n], 0.6, 6) * 0.15, i * 0.065)
        place(b, bell(NOTE["G6"], 1.2, 2.5) * 0.3, 0.33)
        place(b, sparkle(6, 6, 0.045, 0.25), 0.4)
        return finish(b, 0.72, 0.2)
    # Legendary
    b = canvas(2.8)
    place(b, thump(110, 45, 0.3) * 0.6, 0)
    place(b, pad((NOTE["C3"], NOTE["G3"], NOTE["C4"], NOTE["E4"], NOTE["G4"]), 2.4, 0.15, 1.2) * 0.65, 0)
    for i, n in enumerate(("C5", "D5", "E5", "G5", "A5", "C6", "E6", "G6")):
        place(b, marimba(NOTE[n], 0.6, 5) * 0.5, i * 0.06)
        place(b, bell(NOTE[n], 0.7, 5) * 0.18, i * 0.06)
    for n in ("C6", "E6", "G6"):
        place(b, bell(NOTE[n], 1.8, 1.8) * 0.25, 0.5)
    place(b, sparkle(6, 10, 0.05, 0.25), 0.55)
    return finish(b, 0.78, 0.22)


def s_fanfare():  # prestige : grande fanfare
    b = canvas(3.4)
    place(b, thump(100, 40, 0.35) * 0.7, 0)
    place(b, pad((NOTE["C3"], NOTE["G3"], NOTE["C4"], NOTE["E4"], NOTE["G4"]), 1.2, 0.05, 0.4) * 0.6, 0)
    place(b, pad((NOTE["D3"] * 1.0, NOTE["A3"], NOTE["D4"], NOTE["G4"], NOTE["A4"]), 0.8, 0.05, 0.3) * 0.5, 1.0)
    place(b, pad((NOTE["C3"], NOTE["G3"], NOTE["C4"], NOTE["E4"], NOTE["G4"], NOTE["C5"]), 2.0, 0.05, 1.2) * 0.7, 1.6)
    for i, n in enumerate(("C5", "E5", "G5", "C6")):
        place(b, marimba(NOTE[n], 0.5, 5) * 0.5, i * 0.08)
    for i, n in enumerate(("C5", "E5", "G5", "C6", "E6", "G6", "C7")):
        place(b, marimba(NOTE[n], 0.6, 4) * 0.45, 1.6 + i * 0.05)
        place(b, bell(NOTE[n], 0.8, 4) * 0.15, 1.6 + i * 0.05)
    place(b, sparkle(6, 12, 0.05, 0.25), 1.9)
    return finish(b, 0.8, 0.22)


def s_error():  # action impossible : deux notes douces qui descendent
    b = canvas(0.5)
    place(b, marimba(NOTE["E4"], 0.25, 14) * 0.7, 0)
    place(b, marimba(NOTE["C4"], 0.3, 12) * 0.7, 0.09)
    return finish(b, 0.5, 0.08)


# --- Sons choisis par l'auteur dans le « Calm Sounds Pack » (2026-12-02) ---------------------------
# Copies dans assets/audio/calm/ (sons faits maison, libres) ; source : ROBLOX/Assets Pack/Sons/Calm Sounds Pack.

def read_wav(name):
    with wave.open(os.path.join(HERE, "calm", f"{name}.wav"), "rb") as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768


def calm(name, peak, first_stroke=False):
    x = read_wav(name)
    if first_stroke:  # seulement le 1er coup de crayon (choix de l'auteur pour creuser)
        env = np.convolve(np.abs(x), np.ones(441) / 441, "same")
        quiet = np.nonzero(env < env.max() * 0.02)[0]
        start = np.nonzero(env > env.max() * 0.02)[0][0]
        after = quiet[quiet > start + int(0.05 * SR)]
        if len(after):
            x = x[: after[0]]
        f = min(len(x), int(0.01 * SR))
        x = x.copy()
        x[-f:] *= np.linspace(1, 0, f)
    return x / (np.max(np.abs(x)) + 1e-9) * peak


SOUNDS = {
    "ui": (s_ui, "Bouton appuyé"),
    "open": (s_open, "Menu ouvert / stand"),
    "tabOpen": (lambda: calm("keyboard_thock_01", 0.6), "Onglet / menu / fouille ouvert"),
    "tabClose": (lambda: calm("keyboard_thock_02", 0.55), "Onglet / menu / fouille fermé"),
    "tick": (s_tick, "Roulette, compteurs"),
    "dig": (lambda: calm("pencil_scratch_01", 0.7, True), "Coup de pioche (1er coup de crayon)"),
    "coin": (lambda: calm("blip_tiny_03", 0.5), "Argent ramassé"),
    "pick1": (lambda: calm("pick_up_01", 0.65), "Caisse / trésor posé ou repris (1)"),
    "pick2": (lambda: calm("pick_up_02", 0.65), "Caisse / trésor posé ou repris (2)"),
    "pick3": (lambda: calm("pick_up_03", 0.65), "Caisse / trésor posé ou repris (3)"),
    "slam": (s_place, "Niveau gagné (carte qui frappe)"),
    "success": (s_success, "Réclamé, vendu, ouvrier"),
    "buy": (s_buy, "Achat (caisse, aimant)"),
    "levelup": (s_levelup, "Amélioration, recherche"),
    "notify": (s_notify, "Notification, Welcome back"),
    "unlock": (s_unlock, "Cadenas ouvert (nouvel objet)"),
    "whoosh": (s_whoosh, "Téléportation, ascenseur"),
    "lucky": (s_lucky, "Lucky Strike"),
    "found": (s_found, "Caisse trouvée dans la fouille"),
    "reveal1": (lambda: s_reveal(1), "Objet Common"),
    "reveal2": (lambda: s_reveal(2), "Objet Rare"),
    "reveal3": (lambda: s_reveal(3), "Objet Epic"),
    "reveal4": (lambda: s_reveal(4), "Objet Legendary"),
    "fanfare": (s_fanfare, "Prestige"),
    "error": (s_error, "Action impossible"),
}


def write_wav(path, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main():
    os.makedirs(OUT, exist_ok=True)
    gap = 0.4  # silence entre deux sons dans le sprite
    sprite, index, rows = [np.zeros(int(0.1 * SR))], {}, []
    pos = 0.1
    for name, (fn, label) in SOUNDS.items():
        x = fn()
        path = os.path.join(OUT, f"{name}.wav")
        write_wav(path, x)
        dur = len(x) / SR
        index[name] = [round(pos, 4), round(dur, 4)]
        sprite += [x, np.zeros(int(gap * SR))]
        pos += dur + gap
        with open(path, "rb") as f:
            rows.append((name, label, dur, base64.b64encode(f.read()).decode()))
    write_wav(os.path.join(OUT, "sprite.wav"), np.concatenate(sprite))
    with open(os.path.join(OUT, "sprite.json"), "w") as f:
        json.dump(index, f, indent=1)
    # Index lu par le jeu (UIKit.sound) : début et durée de chaque son dans le sprite
    lua = os.path.join(HERE, "..", "..", "src", "StarterPlayer", "StarterPlayerScripts", "ClientMain", "SfxIndex.luau")
    with open(lua, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- Généré par assets/audio/make_sounds.py : ne pas modifier à la main.\n")
        f.write("-- { début (s), durée (s) } de chaque son dans le sprite audio (UIKit.SFX_SPRITE).\n")
        f.write("return {\n")
        for k, (a, d) in index.items():
            f.write(f"\t{k} = {{ {a}, {d} }},\n")
        f.write("}\n")

    cards = "\n".join(
        f'<div class="c"><button onclick="p(\'{n}\')">▶</button><div><b>{l}</b><small>{n} · {d:.2f} s</small></div>'
        f'<audio id="{n}" src="data:audio/wav;base64,{b}"></audio></div>'
        for n, l, d, b in rows
    )
    html = f"""<!doctype html><html lang="fr"><meta charset="utf-8"><title>Sons — Fouilles & Musée</title>
<style>body{{font:16px system-ui;background:#1d2340;color:#fff;max-width:760px;margin:30px auto;padding:0 16px}}
h1{{font-size:22px}}.g{{display:grid;grid-template-columns:1fr 1fr;gap:10px}}
.c{{display:flex;gap:12px;align-items:center;background:#2b3360;border-radius:12px;padding:10px}}
button{{width:48px;height:48px;border-radius:50%;border:0;background:#ffc83d;font-size:20px;cursor:pointer}}
small{{display:block;opacity:.6}}.row{{margin:14px 0}}</style>
<h1>Nouveaux sons — à écouter</h1>
<div class="row"><button onclick="seq(['dig','dig','dig','dig','dig','found'],180)">⛏</button> enchaînement de fouille
&nbsp; <button onclick="seq(['coin','coin','coin','coin'],110)">💰</button> ramassage d'argent</div>
<div class="g">{cards}</div>
<script>function p(n){{const a=document.getElementById(n);a.currentTime=0;a.play()}}
function seq(l,ms){{l.forEach((n,i)=>setTimeout(()=>{{const a=document.getElementById(n).cloneNode();a.play()}},i*ms))}}</script></html>"""
    with open(os.path.join(OUT, "listen.html"), "w", encoding="utf-8") as f:
        f.write(html)
    print(f"{len(SOUNDS)} sons, sprite {pos:.1f} s")


if __name__ == "__main__":
    main()
