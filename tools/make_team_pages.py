# Per la Maglia - genera le pagine di squadra (link da condividere con anteprima) e i dati per le immagini di anteprima.
# Uso: python3 tools/make_team_pages.py https://indirizzo-del-gioco/
import json, re, sys, os, unicodedata, html
SITE = (sys.argv[1] if len(sys.argv) > 1 else "https://perlamaglia.com/").rstrip("/") + "/"
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(root, "index.html"), encoding="utf-8").read()
teams = []
DE = "const BUNDESLIGA = true" in src   # the German teams get their pages (in German) only when the Bundesliga is open
for name in ("TEAMS_A", "TEAMS_B", "TEAMS_C") + (("TEAMS_DE", "TEAMS_DE2") if DE else ()):
    if name == "TEAMS_DE": first_de = len(teams)
    block = re.search(r"const " + name + r" = \[(.*?)\];", src, re.S).group(1)
    teams += re.findall(r'\["([^"]+)","(#[0-9a-f]{6})","(#[0-9a-f]{6})"\]', block)
art = dict(re.findall(r'"?([A-Z][A-Za-zü ]+)"?: "(l\'|la|lo)"', re.search(r"const ART = \{(.*?)\};", src, re.S).group(1)))
def slug(n): return re.sub(r"[^a-z0-9]+", "-", unicodedata.normalize("NFD", n).encode("ascii", "ignore").decode().lower()).strip("-")
def the(n, cap=True):
    a = art.get(n, "il"); s = (a + n) if a == "l'" else (a + " " + n)
    return s[0].upper() + s[1:] if cap else s
def per(n):
    a = art.get(n, "il"); return {"il": "il ", "la": "la ", "lo": "lo ", "l'": "l'"}[a] + n
out = []
for i, (n, c1, c2) in enumerate(teams):
    de = DE and i >= first_de
    s = slug(n); d = os.path.join(root, s); os.makedirs(d, exist_ok=True)
    title = f"{the(n)} ti chiama · Per la Maglia"
    desc = f"Servono i tuoi gol: scegli {per(n)}, fai il cucchiaio al portiere e scala la classifica dei tifosi."
    play = f"Gioca {per(n)} su Per la Maglia"
    if de: title, desc, play = f"{n} ruft dich · Per la Maglia", f"Deine Tore zählen: Spiel für {n}, überlupfe den Torwart und klettere in der Fantabelle.", f"Spiel für {n} bei Per la Maglia"
    e = html.escape
    open(os.path.join(d, "index.html"), "w", encoding="utf-8").write(f'''<!doctype html>
<html lang="{"de" if de else "it"}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(title)}</title><meta name="description" content="{e(desc)}">
<meta property="og:type" content="website"><meta property="og:site_name" content="Per la Maglia">
<meta property="og:title" content="{e(title)}"><meta property="og:description" content="{e(desc)}">
<meta property="og:image" content="{SITE}og/{s}.jpg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta property="og:url" content="{SITE}{s}/"><meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="{c1}"><link rel="icon" href="../icon-192.png">
<script>location.replace("../?team=" + encodeURIComponent({json.dumps(n)}){' + "&lang=de"' if de else ""} + (location.search ? "&" + location.search.slice(1) : ""));</script>
</head><body style="margin:0;background:#070b12;color:#eef2ea;font:18px system-ui,sans-serif;display:grid;place-items:center;min-height:100vh">
<a style="color:#ffc24b" href="../?team={e(n)}{"&amp;lang=de" if de else ""}">{e(play)}</a></body></html>
''')
    out.append({"name": n, "slug": s, "c1": c1, "c2": c2, "the": n if de else the(n), **({"de": True} if de else {})})
if DE:   # the link for the German ads: perlamaglia.com/de/
    os.makedirs(os.path.join(root, "de"), exist_ok=True); t, d = "Fürs Trikot – Per la Maglia", "Wähle dein Team aus der Bundesliga oder 2. Bundesliga, überlupfe den Torwart und hol Punkte für deine Kurve."
    open(os.path.join(root, "de", "index.html"), "w", encoding="utf-8").write(f'''<!doctype html>
<html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{t}</title><meta name="description" content="{d}">
<meta property="og:type" content="website"><meta property="og:site_name" content="Per la Maglia">
<meta property="og:title" content="{t}"><meta property="og:description" content="{d}">
<meta property="og:image" content="{SITE}og/dortmund.jpg"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta property="og:url" content="{SITE}de/"><meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#070b12"><link rel="icon" href="../icon-192.png">
<script>location.replace("../?lang=de" + (location.search ? "&" + location.search.slice(1) : ""));</script>
</head><body style="margin:0;background:#070b12;color:#eef2ea;font:18px system-ui,sans-serif;display:grid;place-items:center;min-height:100vh">
<a style="color:#ffc24b" href="../?lang=de">Jetzt spielen: Per la Maglia</a></body></html>
''')
json.dump(out, open(os.path.join(root, "tools", "teams.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=0)
print(len(out), "pagine di squadra per", SITE)
