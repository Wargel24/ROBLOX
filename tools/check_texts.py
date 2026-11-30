"""Liste les chaînes de code Luau qui ressemblent encore à du français.

Usage : python tools/check_texts.py            (tout src/ et tools/BuildMap.luau)
        python tools/check_texts.py fichier.luau

Ignore les commentaires (-- ...) et les blocs --[[ ... ]].
Sortie : fichier:ligne: "chaîne" ; code de sortie 1 s'il en reste.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ACCENTS = re.compile(r"[àâäçéèêëîïôöùûüÿœæÀÂÇÉÈÊËÎÏÔÙÛŒ]")
FRENCH_WORDS = re.compile(
    r"\b(le|la|les|des|du|une|un|ton|ta|tes|ton|pour|avec|sans|dans|sur|pas|plus|est|sont|"
    r"musée|fouille|creuser|niveau|étage|argent|recherche|permis|ouvrier|socle|joueur|"
    r"acheter|ouvrir|fermer|bientôt|débloque|gagné|gagne|touche|ouvre|pose|objet|objets|"
    r"bravo|nouveau|nouvelle|tout|toutes|tous|aucun|encore|déjà|libre|régions?|boutique)\b",
    re.IGNORECASE,
)
# Textes réservés aux développeurs (console, outil de test) : peuvent rester en français
DEV_ONLY_FILES = {"StudioDebug.luau"}
DEV_LINE = re.compile(r"\b(warn|print|error)\(")
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'|`((?:[^`\\]|\\.)*)`')


def strip_comments(text):
    text = re.sub(r"--\[(=*)\[.*?\]\1\]", lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
    return [re.sub(r"--(?!\[).*$", "", line) for line in text.split("\n")]


def scan(path):
    hits = []
    if path.name in DEV_ONLY_FILES:
        return hits
    for i, line in enumerate(strip_comments(path.read_text(encoding="utf-8")), 1):
        if DEV_LINE.search(line):
            continue
        for m in STRING.finditer(line):
            s = next(g for g in m.groups() if g is not None)
            if ACCENTS.search(s) or FRENCH_WORDS.search(s):
                hits.append(f"{path.relative_to(ROOT)}:{i}: \"{s}\"")
    return hits


def main():
    if len(sys.argv) > 1:
        files = [Path(a).resolve() for a in sys.argv[1:]]
    else:
        files = sorted((ROOT / "src").rglob("*.luau")) + [ROOT / "tools" / "BuildMap.luau"]
    hits = [h for f in files for h in scan(f)]
    print("\n".join(hits) if hits else "OK : aucune chaîne française trouvée")
    print(f"-- {len(hits)} chaîne(s) suspecte(s) dans {len(files)} fichier(s)")
    return 1 if hits else 0


if __name__ == "__main__":
    sys.exit(main())
