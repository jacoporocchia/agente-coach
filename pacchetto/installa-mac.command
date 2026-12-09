#!/bin/bash
# Installer dell'agente coach per Mac (fase di test, senza marketplace).
# Doppio clic. Se macOS lo blocca: Impostazioni di Sistema > Privacy e sicurezza > Apri comunque,
# oppure dal Terminale: bash installa-mac.command
# Si può rilanciare per aggiornare: sostituisce il plugin, non tocca la memoria.

set -e
PKG="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_DEST="$HOME/.agente-coach/plugin"
INSTANZA="$HOME/Desktop/il mio coach"
LAUNCHER="$HOME/Desktop/Avvia coach.command"

echo ""
echo "Agente coach: installazione"
echo "---------------------------"

# Il plugin sta accanto allo script (zip del pacchetto) o una cartella sopra (zip del repository GitHub)
if [ -d "$PKG/plugin/coach" ]; then
  PLUGIN_SRC="$PKG/plugin"
elif [ -d "$PKG/../plugin/coach" ]; then
  PLUGIN_SRC="$(cd "$PKG/../plugin" && pwd)"
else
  echo "Non trovo la cartella plugin/coach accanto a questo script. Scompatta tutto lo zip e riprova."
  read -r -p "Premi Invio per chiudere." _; exit 1
fi

# 1. Claude Code
if ! command -v claude >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/claude" ]; then
  echo "Claude Code non risulta installato."
  echo "Installalo da https://code.claude.com/docs/en/setup, fai il primo accesso, poi rilancia questo script."
  read -r -p "Premi Invio per chiudere." _; exit 1
fi
CLAUDE_BIN="$(command -v claude || echo "$HOME/.local/bin/claude")"

# Modello (facoltativo): COACH_MODEL=<id> prima del comando, oppure quello già nel launcher di un'installazione precedente.
# Senza nessuno dei due, Claude Code usa il suo modello di default.
MODELLO="${COACH_MODEL:-}"
if [ -z "$MODELLO" ] && [ -f "$LAUNCHER" ]; then
  MODELLO=$(grep -oE -- '--model [A-Za-z0-9._-]+' "$LAUNCHER" | head -1 | cut -d' ' -f2)
fi
if [ -n "$MODELLO" ] && ! printf '%s' "$MODELLO" | grep -qE '^[A-Za-z0-9._-]+$'; then
  echo "COACH_MODEL non valido: $MODELLO (ammessi lettere, numeri, punto, trattino, underscore)."
  read -r -p "Premi Invio per chiudere." _; exit 1
fi
MODEL_FLAG=""
[ -n "$MODELLO" ] && MODEL_FLAG="--model $MODELLO " && echo "Modello: $MODELLO"

# 2. Plugin: copiato (o aggiornato) in ~/.agente-coach/plugin
case "$PKG/" in "$PLUGIN_DEST/"*) echo "Scompatta lo zip in un'altra cartella (per esempio Download) e rilancia."; read -r -p "Premi Invio per chiudere." _; exit 1;; esac
rm -rf "$PLUGIN_DEST"
mkdir -p "$PLUGIN_DEST"
cp -R "$PLUGIN_SRC/." "$PLUGIN_DEST/"
chmod +x "$PLUGIN_DEST/coach/hooks/session-start.sh"
VERSIONE=$(grep -o '"version": *"[^"]*"' "$PLUGIN_DEST/coach/.claude-plugin/plugin.json" | head -1 | grep -o '[0-9][0-9.]*')
echo "Plugin $VERSIONE copiato in $PLUGIN_DEST"

# 2b. Comando /coach per Claude Code, anche dall'app desktop: alias in ~/.claude/commands
CMD_DIR="$HOME/.claude/commands"
CMD_FILE="$CMD_DIR/coach.md"
mkdir -p "$CMD_DIR"
if [ -f "$CMD_FILE" ] && ! grep -q "agente-coach-alias" "$CMD_FILE"; then
  echo "Esiste già un comando /coach in $CMD_FILE che non è di questo installer: non lo sostituisco."
else
  cat > "$CMD_FILE" <<'ALIAS'
---
description: Avvia l'agente coach (versione installata in ~/.agente-coach)
argument-hint: "[intake|checkin|sessione|audit|processo|automazione|requisiti|revisione|lezione|eval|memoria|condividi|aiuto] [testo]"
---
<!-- agente-coach-alias: file scritto dall'installer, si riscrive a ogni installazione -->

Questo comando è un alias del comando coach del plugin installato in `__PLUGIN__`.

Leggi il file `__PLUGIN__/commands/coach.md` e segui le sue istruzioni come se fossi stato invocato da lì. Ovunque compaia `${CLAUDE_PLUGIN_ROOT}`, usa il percorso assoluto `__PLUGIN__`.

Argomenti ricevuti da questo comando: $ARGUMENTS
ALIAS
  sed -i '' "s|__PLUGIN__|$PLUGIN_DEST/coach|g" "$CMD_FILE"
  echo "Comando /coach installato in $CMD_FILE"
fi

# 3. Istanza personale: creata solo se non esiste già
if [ -f "$INSTANZA/coach.json" ]; then
  echo "La tua cartella \"il mio coach\" esiste già: memoria lasciata com'è."
else
  read -r -p "Come ti chiami? (lo userà l'agente) " NOME
  mkdir -p "$INSTANZA"
  cp -R "$PLUGIN_DEST/coach/istanza-modello/." "$INSTANZA/"
  NOME_ESC=$(printf '%s' "$NOME" | tr -d '"\\/&')
  sed "s/\"cliente\": \"\"/\"cliente\": \"$NOME_ESC\"/; s/\"creata\": \"\"/\"creata\": \"$(date +%Y-%m-%d)\"/" "$INSTANZA/coach.json" > "$INSTANZA/coach.json.tmp" && mv "$INSTANZA/coach.json.tmp" "$INSTANZA/coach.json"
  echo "Creata la cartella \"il mio coach\" sulla Scrivania."
fi
# Il percorso formativo: copiato in memoria se manca; sostituito solo da un calendario con versione più recente,
# salvando quello del cliente in memoria/percorso-precedente.md (le sue correzioni non si perdono)
versione_calendario() { grep -m1 -oE 'Versione calendario: [0-9-]+' "$1" 2>/dev/null | grep -oE '[0-9-]+$' || true; }
PERCORSO_SRC="$PKG/percorso-ai-talent.md"
PERCORSO_DST="$INSTANZA/memoria/percorso.md"
if [ -f "$PERCORSO_SRC" ]; then
  mkdir -p "$INSTANZA/memoria"
  if [ ! -f "$PERCORSO_DST" ]; then
    cp "$PERCORSO_SRC" "$PERCORSO_DST"
    echo "Aggiunto il calendario del percorso in memoria/percorso.md."
  else
    CAL_NUOVA=$(versione_calendario "$PERCORSO_SRC")
    CAL_ATTUALE=$(versione_calendario "$PERCORSO_DST")
    if [ -n "$CAL_NUOVA" ] && [[ "$CAL_NUOVA" > "$CAL_ATTUALE" ]]; then
      cp "$PERCORSO_DST" "$INSTANZA/memoria/percorso-precedente.md"
      cp "$PERCORSO_SRC" "$PERCORSO_DST"
      echo "Calendario del percorso aggiornato (versione $CAL_NUOVA). Quello che avevi è in memoria/percorso-precedente.md."
    fi
  fi
fi

# 4. Avvio con doppio clic dalla Scrivania
cat > "$LAUNCHER" <<LAUNCH
#!/bin/bash
cd "$INSTANZA"
exec "$CLAUDE_BIN" ${MODEL_FLAG}--plugin-dir "$PLUGIN_DEST/coach" "/coach"
LAUNCH
chmod +x "$LAUNCHER"

# 5. Comando "coach" nel Terminale
RC="$HOME/.zshrc"
touch "$RC"
sed -i '' '/^# agente coach$/d; /^alias coach=/d' "$RC" 2>/dev/null || true
if ! grep -q "alias coach=" "$RC"; then
  printf '\n# agente coach\nalias coach='"'"'cd "%s" && claude %s--plugin-dir "%s/coach" "/coach"'"'"'\n' "$INSTANZA" "$MODEL_FLAG" "$PLUGIN_DEST" >> "$RC"
fi

echo ""
echo "Fatto. Per partire:"
echo "  - doppio clic su \"Avvia coach\" sulla Scrivania, oppure"
echo "  - scrivi coach in un nuovo Terminale."
echo "All'avvio parla per primo il coach: ti guida lui. Per vedere i comandi: /coach aiuto"
echo ""
read -r -p "Vuoi avviarlo adesso? (s/n) " SUBITO
if [ "$SUBITO" = "s" ] || [ "$SUBITO" = "S" ]; then
  cd "$INSTANZA" && exec "$CLAUDE_BIN" ${MODEL_FLAG}--plugin-dir "$PLUGIN_DEST/coach" "/coach"
fi
