# Copia di partite, giocatori e sfottò fuori da Supabase: python3 tools/copia.py cartella/
# Usa la chiave pubblica del gioco (sola lettura, le stesse righe che vede chi gioca). NON mettere i file in questo progetto: è pubblico.
import csv, gzip, json, os, re, sys, urllib.request
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sb = re.search(r'const SB = \{[^}]*?url: "([^"]+)"[^}]*?key: "([^"]+)"', open(os.path.join(root, "index.html"), encoding="utf-8").read(), re.S)
out = sys.argv[1]; os.makedirs(out, exist_ok=True)
def get(path):
    r = urllib.request.Request(sb[1] + "/rest/v1/" + path, headers={"apikey": sb[2], "Prefer": "count=exact"})
    with urllib.request.urlopen(r, timeout=60) as f: return json.load(f), int(f.headers["Content-Range"].split("/")[1])
for t in ("games", "players", "taunts"):
    rows, total, last = [], None, None
    while True:   # by id, not by page number: a game that arrives meanwhile cannot shift the rows
        part, n = get(f"{t}?select=*&order=id.asc&limit=1000" + (f"&id=gt.{last}" if last else ""))
        total = n if total is None else total
        if not part: break
        rows += part; last = part[-1]["id"]
    if len(rows) < total: sys.exit(f"{t}: scaricate {len(rows)} righe su {total}, copia NON valida")
    with gzip.open(os.path.join(out, t + ".csv.gz"), "wt", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, rows[0].keys()); w.writeheader(); w.writerows(rows)
    print(t, len(rows), "righe")
