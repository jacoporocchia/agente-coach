#!/usr/bin/env bash
# Costruisce lo zip da dare a chi prova l'agente: agente-coach-pacchetto-<versione>.zip nella cartella del progetto.
# Uso: bash pacchetto/costruisci-pacchetto.sh   (da qualsiasi cartella)
# Dentro lo zip: agente-coach/{installa-*, LEGGIMI.md, percorso-ai-talent.md, plugin/, processo-agente-coach.docx}.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
PROJ="$(cd "$HERE/.." && pwd)"
VER=$(grep -o '"version": *"[^"]*"' "$PROJ/plugin/coach/.claude-plugin/plugin.json" | head -1 | grep -o '[0-9][0-9.]*')
[ -n "$VER" ] || { echo "Versione non trovata in plugin.json"; exit 1; }

python3 "$PROJ/plugin/coach/tests/check_structure.py" || { echo "Test falliti: zip non costruito."; exit 1; }

STAGE="$(mktemp -d)/agente-coach"
mkdir -p "$STAGE"
cp "$HERE/installa-mac.command" "$HERE/installa-windows.cmd" "$HERE/installa-windows.ps1" "$HERE/LEGGIMI.md" "$HERE/percorso-ai-talent.md" "$STAGE/"
chmod +x "$STAGE/installa-mac.command"
# solo la versione anonimizzata del documento di processo: quella alla radice contiene riferimenti personali
cp "$HERE/processo-agente-coach.docx" "$STAGE/"
mkdir -p "$STAGE/plugin"
# il plugin senza file di sistema; le skill con tutti i loro file di metodo
rsync -a --exclude '.DS_Store' --exclude '__pycache__' "$PROJ/plugin/" "$STAGE/plugin/"

OUT="$PROJ/agente-coach-pacchetto-$VER.zip"
rm -f "$OUT"
(cd "$(dirname "$STAGE")" && zip -q -r -X "$OUT" agente-coach)
rm -rf "$(dirname "$STAGE")"

# controllo dello zip prodotto: i file che servono ci sono, quelli di sistema no
ELENCO="$(unzip -Z1 "$OUT")"
for f in installa-mac.command installa-windows.cmd installa-windows.ps1 LEGGIMI.md percorso-ai-talent.md processo-agente-coach.docx \
         plugin/coach/.claude-plugin/plugin.json plugin/coach/commands/coach.md plugin/coach/istanza-modello/coach.json \
         plugin/coach/istanza-modello/memoria/profilo.md plugin/coach/istanza-modello/memoria/sessioni/LEGGIMI.md \
         plugin/coach/istanza-modello/artefatti/requisiti/LEGGIMI.md; do
  printf '%s\n' "$ELENCO" | grep -qx "agente-coach/$f" || { echo "Zip incompleto: manca $f"; rm -f "$OUT"; exit 1; }
done
if printf '%s\n' "$ELENCO" | grep -qE '(\.DS_Store|__pycache__)'; then echo "Zip con file di sistema"; rm -f "$OUT"; exit 1; fi
echo "Costruito: $OUT ($(du -h "$OUT" | cut -f1))"
