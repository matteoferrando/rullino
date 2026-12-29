#!/usr/bin/env python3
"""Raccoglie i testi italiani dell'app (codice Swift e catalogo JSON) da tradurre.

Uso: python3 Tools/lingua/estrai.py <cartella di uscita>
Scrive tutti.json (elenco completo), nuovi.json (quelli che en.json non ha ancora) e scartati.txt.
Le interpolazioni Swift diventano %@: a tempo di esecuzione Lingua.swift le riconosce come modelli.
"""
import json, pathlib, re, sys

root = pathlib.Path(__file__).resolve().parents[2]
out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)

LIT = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
# testi che non si mostrano mai: identificatori, chiavi, nomi di file
ID = re.compile(r'^[a-z0-9][a-z0-9\-_.:/+]*$')
WORD = re.compile(r"[A-Za-zÀ-ÿ]{2,}")
# parole singole minuscole che invece sono testo da mostrare
SHOWN = set("posa pose fotografia fotografie manuale automatica esposimetro stop subito pronta pronto carica minuti ore ora secondi rullino rullini pellicola pellicole macchina ottica filtro filtri sviluppo nessuno nessuna chiaro scuro normale".split())
SKIP_FILES = {"Selftest.swift", "Snapshots.swift"}

def interp(s):
    """Sostituisce \\( … ) con %@ tenendo conto delle parentesi annidate."""
    res, i = [], 0
    while i < len(s):
        if s.startswith("\\(", i):
            depth, j = 1, i + 2
            while j < len(s) and depth:
                depth += s[j] == "("; depth -= s[j] == ")"; j += 1
            res.append("%@"); i = j
        else:
            res.append(s[i]); i += 1
    return "".join(res)

def unescape(s):
    s = re.sub(r"\\u\{([0-9a-fA-F]+)\}", lambda m: chr(int(m.group(1), 16)), s)
    return s.replace('\\"', '"').replace("\\n", "\n").replace("\\t", "\t").replace("\\\\", "\\")

found, dropped = {}, set()
def take(text, where):
    text = text.strip() if "\n" not in text else text
    if not text or not WORD.search(text.replace("%@", "")):
        return
    if ID.match(text) and text not in SHOWN:
        dropped.add(text); return
    found.setdefault(text, where)

for f in sorted((root / "App").rglob("*.swift")):
    if f.name in SKIP_FILES: continue
    for n, line in enumerate(f.read_text().splitlines(), 1):
        code = line.split("//")[0] if '"' not in line.split("//")[0][-1:] else line
        stripped = line.lstrip()
        if stripped.startswith("//"): continue
        for m in LIT.finditer(line):
            # i commenti in coda alla riga non contano
            if "//" in line[:m.start()] and line[:m.start()].count('"') % 2 == 0 and re.search(r"(^|[^:])//", line[:m.start()]): continue
            take(unescape(interp(m.group(1))), f"{f.relative_to(root)}:{n}")

def walk(v, where):
    if isinstance(v, dict):
        for k, x in v.items():
            if k in ("blurb", "note", "title", "description") and isinstance(x, str): take(x, where)
            else: walk(x, where)
    elif isinstance(v, list):
        for x in v: walk(x, where)

for f in sorted((root / "App/Core/Resources").glob("*.json")):
    walk(json.loads(f.read_text()), str(f.relative_to(root)))

have = {}
en = root / "App/Support/en.json"
if en.exists(): have = json.loads(en.read_text())
todo = {k: w for k, w in found.items() if k not in have}
(out / "tutti.json").write_text(json.dumps(sorted(found), ensure_ascii=False, indent=0))
(out / "nuovi.json").write_text(json.dumps(sorted(todo), ensure_ascii=False, indent=0))
(out / "scartati.txt").write_text("\n".join(sorted(dropped)))
(out / "dove.json").write_text(json.dumps(found, ensure_ascii=False, indent=0))
stale = [k for k in have if k not in found]
print(f"testi: {len(found)}  da tradurre: {len(todo)}  scartati: {len(dropped)}  non più usati: {len(stale)}")
