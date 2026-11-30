"""Petit outil de remplacement exact (garde les fins de ligne CRLF/LF du fichier). Usage interne."""
import re
class F:
    def __init__(self, path):
        self.path = path
        raw = open(path, encoding='utf-8', newline='').read()
        self.crlf = '\r\n' in raw
        self.s = raw.replace('\r\n', '\n')
    def rep(self, a, b, count=1):
        n = self.s.count(a)
        assert n == count, f"{self.path}: {n}x {a[:80]!r}"
        self.s = self.s.replace(a, b)
    def sub(self, pat, b, count=1):
        new, n = re.subn(pat, b, self.s, flags=re.M)
        assert n == count, f"{self.path}: {n}x /{pat}/"
        self.s = new
    def save(self):
        out = self.s.replace('\n', '\r\n') if self.crlf else self.s
        open(self.path, 'w', encoding='utf-8', newline='').write(out)
