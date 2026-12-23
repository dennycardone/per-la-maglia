# Per la Maglia

Ogni tuo gol vale per la tua squadra. Scegli la tua squadra del cuore, scavalca il portiere col cucchiaio e porta punti alla classifica settimanale dei tifosi.

Gioca: https://perlamaglia.com/

## Com'è fatto

- `index.html`: tutto il gioco. `sw.js`: apertura senza rete e aggiornamenti (il numero `perlamaglia-vNN` cresce a ogni pubblicazione).
- `supabase/`: gli script del database, in ordine di numero. `controllo_settimanale.sql`: punti sospetti, errori, copie di sicurezza.
- `tools/make_team_pages.py`: pagine di squadra. `tools/prova.js` e `tools/prova.sql`: prove da lanciare prima di pubblicare. `tools/copia.py`: copia delle partite fuori da Supabase.
- Partite, classifiche e sfottò stanno su Supabase. La pagina è servita da GitHub Pages, ramo `main`, su perlamaglia.com.

## Pubblicare

1. `node tools/prova.js` deve dire "tutto a posto".
2. Ramo `backup-vNN` dalla versione online, unione in `main`, numero nuovo in `sw.js`, push.

## Installarlo sul telefono

- **Android:** Play Store, oppure il tasto **Installa** nella home.
- **iPhone (Safari):** Condividi → **Aggiungi alla schermata Home**.
