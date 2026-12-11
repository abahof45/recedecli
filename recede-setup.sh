#!/bin/sh
# recede — single-file installer (the program is embedded below)
#   usage:  sh recede-setup.sh
#  - copies `recede` into a bin directory
#  - makes sure that directory is on your PATH (fixes "recede: command not found")
#  - lets you choose a backend: Recede / one OpenRouter free model / ALL at once
SELF="$0"
[ -f "$SELF" ] || { echo "run this as a file:  sh recede-setup.sh   (not piped)"; exit 1; }

if [ -t 1 ]; then G='\033[38;5;78m'; Y='\033[38;5;221m'; C='\033[38;5;117m'; N='\033[0m'; else G=; Y=; C=; N=; fi
ok()   { printf "${G}✓${N} %s\n" "$*"; }
warn() { printf "${Y}!${N} %s\n" "$*"; }
on_path() { case ":$PATH:" in *":$1:"*) return 0 ;; esac; return 1; }

# ── 1. install the script ─────────────────────────────────────────
if [ -n "$RECEDE_INSTALL_DIR" ]; then DEST="$RECEDE_INSTALL_DIR"
elif [ "$(id -u)" = 0 ]; then DEST="/usr/local/bin"
else DEST="$HOME/.local/bin"; fi
mkdir -p "$DEST" || { echo "cannot create $DEST"; exit 1; }
# extract the embedded program (everything after the __PAYLOAD__ marker line)
sed '1,/^__PAYLOAD__$/d' "$SELF" > "$DEST/recede" && chmod +x "$DEST/recede" || { echo "install failed"; exit 1; }
[ -s "$DEST/recede" ] || { echo "install failed: embedded payload missing"; exit 1; }
# strip Windows line endings if the file was edited on Windows
if grep -q "$(printf '\r')" "$DEST/recede" 2>/dev/null; then
  tr -d '\r' < "$DEST/recede" > "$DEST/recede.tmp" && mv "$DEST/recede.tmp" "$DEST/recede" && chmod +x "$DEST/recede"
fi
ok "installed to $DEST/recede"

# ── 2. make sure it is on PATH ────────────────────────────────────
NEEDS_RELOAD=0
if ! on_path "$DEST"; then
  warn "$DEST is not on your PATH — that is why 'recede' says command not found."
  START='# >>> recede >>>'; END='# <<< recede <<<'
  add_block() {  # file, line
    f="$1"; mkdir -p "$(dirname "$f")"; touch "$f"
    if ! grep -q "$START" "$f" 2>/dev/null; then
      printf '\n%s\n%s\n%s\n' "$START" "$2" "$END" >> "$f"
      ok "added PATH entry to $f"
    fi
  }
  case "$DEST" in "$HOME"/*) DEST_EXPR="\$HOME/${DEST#"$HOME"/}" ;; *) DEST_EXPR="$DEST" ;; esac
  LINE="export PATH=\"$DEST_EXPR:\$PATH\""
  case "$(basename "${SHELL:-sh}")" in
    zsh)  add_block "$HOME/.zshrc" "$LINE"; [ -f "$HOME/.zprofile" ] && add_block "$HOME/.zprofile" "$LINE" ;;
    bash) add_block "$HOME/.bashrc" "$LINE"; [ -f "$HOME/.bash_profile" ] && add_block "$HOME/.bash_profile" "$LINE" ;;
    fish) add_block "$HOME/.config/fish/config.fish" "fish_add_path $DEST_EXPR" ;;
    *)    add_block "$HOME/.profile" "$LINE" ;;
  esac
  [ -f "$HOME/.profile" ] && add_block "$HOME/.profile" "$LINE"
  NEEDS_RELOAD=1

  # optional: link into /usr/local/bin so it works in THIS terminal immediately
  if on_path /usr/local/bin && [ "$(id -u)" != 0 ] && [ -t 0 ]; then
    printf "Also link it into /usr/local/bin so it works right now in every terminal? (needs sudo) [Y/n] "
    read -r ans
    case "$ans" in
      n|N) ;;
      *) if [ -w /usr/local/bin ]; then ln -sf "$DEST/recede" /usr/local/bin/recede
         else sudo ln -sf "$DEST/recede" /usr/local/bin/recede; fi \
         && { ok "linked /usr/local/bin/recede"; NEEDS_RELOAD=0; } || warn "could not create the link" ;;
    esac
  fi
fi

# ── 3. backend setup ──────────────────────────────────────────────
if [ -t 0 ] && [ -t 1 ]; then
  printf "\nSet up your AI backend now? [Y/n] "
  read -r ans
  case "$ans" in
    n|N) echo "Skipped. Run  recede --setup  any time." ;;
    *)   "$DEST/recede" --setup ;;
  esac
else
  echo "Run  recede --setup  to choose a backend."
fi

# ── 4. wrap up ────────────────────────────────────────────────────
echo
if [ "$NEEDS_RELOAD" = 1 ]; then
  printf "${C}One last step${N} — load the new PATH in this terminal:\n"
  case "$(basename "${SHELL:-sh}")" in
    zsh)  echo "    source ~/.zshrc" ;;
    bash) echo "    source ~/.bashrc" ;;
    fish) echo "    source ~/.config/fish/config.fish" ;;
    *)    echo "    . ~/.profile" ;;
  esac
  echo "  (or just open a new terminal window), then run:  recede"
  echo "  Run it right now without reloading:  $DEST/recede"
else
  ok "ready — run:  recede"
fi
echo "Switch backends/models any time:  recede --setup   or   /model inside a session"
exit 0
__PAYLOAD__
#!/bin/sh
# ════════════════════════════════════════════════════════════════════
#  recede — an agentic coding CLI for your terminal
#  Reads & writes files, runs commands, fixes its own errors and keeps
#  building until the task is done. Powered by the Recede AI API.
#
#  Requires: sh, curl, jq   (python3 is used for edit_file if present)
# ════════════════════════════════════════════════════════════════════

VERSION="1.3.0"
API_URL="${RECEDE_URL:-https://recedeaigo.lovable.app/api/public/v1/chat}"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/recede"
CONF_FILE="$CONF_DIR/config"
RECEDE_API_URL="https://recedeaigo.lovable.app/api/public/v1/chat"
OR_URL="${OPENROUTER_URL:-https://openrouter.ai/api/v1/chat/completions}"
OR_MODELS_URL="https://openrouter.ai/api/v1/models"
AX_URL="${APINEX_URL:-https://api.apinex.bond/v1/chat/completions}"
AX_MODELS_URL="https://api.apinex.bond/v1/models"
RQ_URL="${REQUESTY_URL:-https://router.requesty.ai/v1/chat/completions}"
RQ_MODELS_URL="https://router.requesty.ai/v1/models"
NV_URL="${NVIDIA_URL:-https://integrate.api.nvidia.com/v1/chat/completions}"
NV_MODELS_URL="${NVIDIA_MODELS_URL:-https://integrate.api.nvidia.com/v1/models}"
GQ_URL="${GROQ_URL:-https://api.groq.com/openai/v1/chat/completions}"
GQ_MODELS_URL="${GROQ_MODELS_URL:-https://api.groq.com/openai/v1/models}"
ZA_URL="${ZAI_URL:-https://api.z.ai/api/paas/v4/chat/completions}"
SETUP_ONLY=0
LAST_MODEL=""
CMD_TIMEOUT="${RECEDE_CMD_TIMEOUT:-300}"   # seconds per command
MAX_STEPS="${RECEDE_MAX_STEPS:-0}"         # 0 = unlimited
ASK=1                                      # 1 = confirm each command (DEFAULT), 0 = auto
TASK=""
INTERRUPTED=0
APPROVE_ALL=0
SPIN_PID=""
TMP=""

# ───────────────────────── colours ─────────────────────────
if [ -t 1 ] && [ -z "$NO_COLOR" ]; then
  ESC=$(printf '\033')
  RST="${ESC}[0m"; BOLD="${ESC}[1m"; DIM="${ESC}[2m"
  col() { printf '%s[38;5;%sm' "$ESC" "$1"; }
  ACC=$(col 141); GRN=$(col 78); RED=$(col 203); YEL=$(col 221)
  CYN=$(col 117); GRY=$(col 244); PNK=$(col 213)
  HIDE="${ESC}[?25l"; SHOW="${ESC}[?25h"; CLR="${ESC}[K"
  FANCY=1
else
  ESC=""; RST=""; BOLD=""; DIM=""; ACC=""; GRN=""; RED=""; YEL=""
  CYN=""; GRY=""; PNK=""; HIDE=""; SHOW=""; CLR=""; FANCY=0
  col() { :; }
fi

# ───────────────────────── helpers ─────────────────────────
need()      { command -v "$1" >/dev/null 2>&1; }
term_cols() { tput cols 2>/dev/null || echo 80; }
nap()       { [ "$FANCY" = 1 ] && sleep "$1"; return 0; }
die()       { printf '%s✗%s %s\n' "$RED" "$RST" "$*" >&2; exit 1; }
warn()      { printf '  %s!%s %s\n' "$YEL" "$RST" "$*"; }
res()       { printf '%s\n' "$1" >> "$RES"; }

cleanup() {
  [ -n "$SPIN_PID" ] && kill "$SPIN_PID" 2>/dev/null
  printf '%s' "$SHOW"
  [ -n "$TMP" ] && rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 143' TERM HUP
trap 'INTERRUPTED=1' INT

usage() {
  cat <<EOF
recede $VERSION — agentic coding CLI

Usage:
  recede                    start interactive session
  recede "build a todo app" run a single task, then exit
  recede -y                 auto mode: run commands without asking (sudo still asks)

Options:
  -y, --auto       don't ask before each command (sudo/outside-project writes still ask)
  -a, --ask        confirm every command (this is the default)
  --setup          choose backend: Recede, OpenRouter, ApiNex, Requesty, a custom endpoint, or ALL at once
  --reset-key      forget the saved keys and backend choice
  -v, --version    print version
  -h, --help       this help

Environment:
  RECEDE_API_KEY        Recede API key (overrides saved key)
  OPENROUTER_API_KEY    OpenRouter key (overrides saved key)
  RECEDE_PROVIDER       recede | openrouter | apinex | requesty | nvidia | groq | zai | custom | all (overrides saved choice)
  APINEX_API_KEY        ApiNex key, sk-apx… (overrides saved key)
  REQUESTY_API_KEY      Requesty key (overrides saved key)
  NVIDIA_API_KEY        NVIDIA NIM API key (overrides saved key)
  GROQ_API_KEY          Groq API key (overrides saved key)
  ZAI_API_KEY            Z.ai API key (overrides saved key)
  RECEDE_MODEL          model slug for OpenRouter/ApiNex/Requesty/custom (overrides saved choice)
  RECEDE_ALL_MODELS     comma-separated slugs for all-at-once mode
  RECEDE_URL            API endpoint override
  RECEDE_CMD_TIMEOUT    seconds before a command is killed (default 300)
  RECEDE_MAX_STEPS      max agent steps per task, 0 = unlimited (default 0)
  NO_COLOR              disable colours/animations

In-session commands:  /help  /clear  /auto  /ask  /model  /cd <dir>  /exit   and  !<shell cmd>
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)    usage; exit 0 ;;
    -v|--version) echo "recede $VERSION"; exit 0 ;;
    -a|--ask)     ASK=1 ;;
    -y|--auto)    ASK=0 ;;
    --setup)      SETUP_ONLY=1 ;;
    --reset-key)  rm -f "$CONF_FILE"; echo "Saved keys and backend choice removed."; exit 0 ;;
    --)           shift; TASK="$*"; break ;;
    *)            TASK="${TASK:+$TASK }$1" ;;
  esac
  shift
done

# ───────────────────────── spinner ─────────────────────────
spin_start() {
  [ "$FANCY" = 1 ] || return 0
  _label="$1"
  printf '%s' "$HIDE"
  (
    trap 'exit 0' TERM
    i=0
    while :; do
      for f in ⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏; do
        case $((i / 3 % 4)) in 0) c="$ACC";; 1) c="$PNK";; 2) c="$CYN";; *) c="$PNK";; esac
        printf '\r  %s%s%s %s%s%s %s%ss%s%s' "$c" "$f" "$RST" "$GRY" "$_label" "$RST" "$DIM" "$((i / 10))" "$RST" "$CLR"
        i=$((i + 1))
        sleep 0.1
      done
    done
  ) &
  SPIN_PID=$!
}

spin_stop() {
  [ "$FANCY" = 1 ] || return 0
  if [ -n "$SPIN_PID" ]; then
    kill "$SPIN_PID" 2>/dev/null
    wait "$SPIN_PID" 2>/dev/null
    SPIN_PID=""
  fi
  printf '\r%s%s' "$CLR" "$SHOW"
}

# ───────────────────────── deps & key ─────────────────────────
detect_pm() {
  PM=""
  for p in apt-get brew dnf pacman apk zypper; do
    if need "$p"; then PM="$p"; return; fi
  done
}

pm_install_cmd() {
  case "$PM" in
    apt-get) echo "sudo apt-get install -y $1" ;;
    brew)    echo "brew install $1" ;;
    dnf)     echo "sudo dnf install -y $1" ;;
    pacman)  echo "sudo pacman -S --noconfirm $1" ;;
    apk)     echo "sudo apk add $1" ;;
    zypper)  echo "sudo zypper install -y $1" ;;
  esac
}

ensure_deps() {
  for d in curl jq; do
    need "$d" && continue
    printf '%s✗%s missing dependency: %s%s%s\n' "$RED" "$RST" "$BOLD" "$d" "$RST"
    detect_pm
    ic=$(pm_install_cmd "$d")
    [ "$(id -u)" = 0 ] && ic=${ic#sudo }
    [ -z "$ic" ] && die "please install '$d' manually and re-run."
    printf '  install with %s%s%s ? [Y/n] ' "$CYN" "$ic" "$RST"
    read -r a
    case "$a" in n|N) die "'$d' is required." ;; esac
    sh -c "$ic" || die "could not install $d"
  done
}

cfg_get() { [ -f "$CONF_FILE" ] && sed -n "s/^$1=//p" "$CONF_FILE" | head -n1; }

cfg_save() {
  mkdir -p "$CONF_DIR" && chmod 700 "$CONF_DIR"
  ( umask 077
    { printf 'provider=%s\n'   "$CFG_PROVIDER"
      printf 'api_key=%s\n'    "$CFG_RC_KEY"
      printf 'or_key=%s\n'     "$CFG_OR_KEY"
      printf 'or_model=%s\n'   "$CFG_OR_MODEL"
      printf 'ax_key=%s\n'     "$CFG_AX_KEY"
      printf 'ax_model=%s\n'   "$CFG_AX_MODEL"
      printf 'rq_key=%s\n'     "$CFG_RQ_KEY"
      printf 'rq_model=%s\n'   "$CFG_RQ_MODEL"
      printf 'nv_key=%s\n'     "$CFG_NV_KEY"
      printf 'nv_model=%s\n'   "$CFG_NV_MODEL"
      printf 'gq_key=%s\n'    "$CFG_GQ_KEY"
      printf 'gq_model=%s\n'  "$CFG_GQ_MODEL"
      printf 'za_key=%s\n'    "$CFG_ZA_KEY"
      printf 'za_model=%s\n'  "$CFG_ZA_MODEL"
      printf 'cu_name=%s\n'    "$CFG_CU_NAME"
      printf 'cu_url=%s\n'     "$CFG_CU_URL"
      printf 'cu_key=%s\n'     "$CFG_CU_KEY"
      printf 'cu_model=%s\n'   "$CFG_CU_MODEL"
      printf 'all_models=%s\n' "$CFG_ALL_MODELS"
      printf 'all_recede=%s\n' "$CFG_ALL_RECEDE"
      printf 'all_extra=%s\n'  "$CFG_ALL_EXTRA"; } > "$CONF_FILE" )
}

apply_env() {  # effective values = env override > saved config
  PROVIDER="${RECEDE_PROVIDER:-$CFG_PROVIDER}"
  RC_KEY="${RECEDE_API_KEY:-$CFG_RC_KEY}"
  OR_KEY="${OPENROUTER_API_KEY:-$CFG_OR_KEY}";  OR_MODEL="$CFG_OR_MODEL"
  AX_KEY="${APINEX_API_KEY:-$CFG_AX_KEY}";    AX_MODEL="$CFG_AX_MODEL"
  RQ_KEY="${REQUESTY_API_KEY:-$CFG_RQ_KEY}";  RQ_MODEL="$CFG_RQ_MODEL"
  NV_KEY="${NVIDIA_API_KEY:-$CFG_NV_KEY}"; NV_MODEL="$CFG_NV_MODEL"
  GQ_KEY="${GROQ_API_KEY:-$CFG_GQ_KEY}"; GQ_MODEL="$CFG_GQ_MODEL"
  ZA_KEY="${ZAI_API_KEY:-$CFG_ZA_KEY}"; ZA_MODEL="$CFG_ZA_MODEL"
  CU_NAME="${CFG_CU_NAME:-custom}"; CU_URL="$CFG_CU_URL"; CU_KEY="$CFG_CU_KEY"; CU_MODEL="$CFG_CU_MODEL"
  ALL_MODELS="${RECEDE_ALL_MODELS:-$CFG_ALL_MODELS}"
  ALL_RECEDE="${RECEDE_ALL_INCLUDE:-$CFG_ALL_RECEDE}"
  ALL_EXTRA="$CFG_ALL_EXTRA"
  # generic OpenAI-compatible backend (OpenRouter / ApiNex / Requesty / custom)
  OAI=0; OAI_NAME=""; OAI_URL=""; OAI_KEY=""; OAI_MODEL=""
  case "$PROVIDER" in
    openrouter) OAI=1; OAI_NAME="OpenRouter"; OAI_URL="$OR_URL"; OAI_KEY="$OR_KEY"; OAI_MODEL="$OR_MODEL" ;;
    requesty)   OAI=1; OAI_NAME="Requesty";   OAI_URL="$RQ_URL"; OAI_KEY="$RQ_KEY"; OAI_MODEL="$RQ_MODEL" ;;
    nvidia)     OAI=1; OAI_NAME="NVIDIA NIM"; OAI_URL="$NV_URL"; OAI_KEY="$NV_KEY"; OAI_MODEL="$NV_MODEL" ;;
    groq)       OAI=1; OAI_NAME="Groq"; OAI_URL="$GQ_URL"; OAI_KEY="$GQ_KEY"; OAI_MODEL="$GQ_MODEL" ;;
    zai)        OAI=1; OAI_NAME="Z.ai GLM Flash (free)"; OAI_URL="$ZA_URL"; OAI_KEY="$ZA_KEY"; OAI_MODEL="$ZA_MODEL" ;;
    apinex)     OAI=1; OAI_NAME="ApiNex";     OAI_URL="$AX_URL"; OAI_KEY="$AX_KEY"; OAI_MODEL="$AX_MODEL" ;;
    custom)     OAI=1; OAI_NAME="$CU_NAME";   OAI_URL="$CU_URL"; OAI_KEY="$CU_KEY"; OAI_MODEL="$CU_MODEL" ;;
  esac
  [ "$OAI" = 1 ] && [ -n "$RECEDE_MODEL" ] && OAI_MODEL="$RECEDE_MODEL"
  case "$PROVIDER" in
    openrouter|apinex|requesty|nvidia|groq|zai|custom) BACKEND="$OAI_NAME · $OAI_MODEL" ;;
    all)
      cnt=$(printf '%s' "$ALL_MODELS" | tr ',' '\n' | grep -c .)
      [ "$ALL_RECEDE" = 1 ] && cnt=$((cnt + 1))
      BACKEND="ALL · racing $cnt+ models" ;;
    *) BACKEND="Recede" ;;
  esac
}

read_secret() {  # prompt -> sets SECRET
  printf '%s' "$1"
  [ -t 0 ] && stty -echo 2>/dev/null
  read -r SECRET
  [ -t 0 ] && stty echo 2>/dev/null
  printf '\n'
}

# Google "preview" models are intentionally excluded everywhere
is_google_preview() {
  case "$1" in google/*[Pp][Rr][Ee][Vv][Ii][Ee][Ww]*) return 0 ;; esac
  return 1
}

# models that cannot act as a chat agent (tool-call-only / constrained decoders)
is_unsupported_model() {
  case "$1" in */*toolcall*|*/*tool-call*|scaledown/*|*content-safety*|*safety-guard*|*guard*) return 0 ;; esac
  return 1
}

# live list of FREE OpenRouter chat models -> $TMP/models.tsv  (id <TAB> context <TAB> name)
fetch_free_models() {
  : > "$TMP/models.tsv"
  curl -sS -m 25 "$OR_MODELS_URL" 2>/dev/null | jq -r '
      .data[]
      | select((((.pricing.prompt // "1") | tonumber? // 1) == 0) and (((.pricing.completion // "1") | tonumber? // 1) == 0))
      | select((.architecture.output_modalities // ["text"]) | index("text"))
      | select(.id | test("embed|safety|guard|transcribe|tts|rerank|image|toolcall|tool-call") | not)
      | select(((.id | startswith("google/")) and ((.id + " " + (.name // "")) | test("preview"; "i"))) | not)
      | [.id, (.context_length // 0), (.name // .id)] | @tsv' 2>/dev/null \
    | sort -t "$(printf '\t')" -k2,2nr > "$TMP/models.tsv"
  if [ ! -s "$TMP/models.tsv" ]; then
    printf '%s\t%s\t%s\n' \
      "nvidia/nemotron-3-ultra-550b-a55b:free" 1000000 "NVIDIA: Nemotron 3 Ultra (free)" \
      "google/gemma-4-31b-it:free" 262144 "Google: Gemma 4 31B (free)" \
      "google/gemma-4-26b-a4b-it:free" 262144 "Google: Gemma 4 26B A4B (free)" \
      "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free" 256000 "NVIDIA: Nemotron 3 Nano Omni (free)" > "$TMP/models.tsv"
    MODELS_SRC="built-in list (could not reach OpenRouter)"
  else
    MODELS_SRC="live from openrouter.ai"
  fi
}

# print $TMP/models.tsv  (id, context, name, [note]) as a numbered menu; sets $shown
print_models() {  # heading, source note
  total=$(wc -l < "$TMP/models.tsv" | tr -d ' ')
  [ "$total" -gt 25 ] && shown=25 || shown=$total
  printf '%s\n  %s◆ %s%s %s(%s)%s\n\n' "$CLR" "$ACC" "$1" "$RST" "$GRY" "$2" "$RST"
  i=0
  while IFS="$(printf '\t')" read -r mid mctx mname mnote; do
    i=$((i + 1)); [ $i -gt "$shown" ] && break
    if [ "$mname" = "$mid" ] || [ -z "$mname" ]; then
      printf '   %s%2s%s  %s%s%s' "$CYN" "$i" "$RST" "$BOLD" "$mid" "$RST"
      [ "${mctx:-0}" -gt 0 ] 2>/dev/null && printf '  %s%sK%s' "$GRY" "$((mctx / 1000))" "$RST"
    else
      if [ "${mctx:-0}" -gt 0 ] 2>/dev/null; then ck="$((mctx / 1000))K"; else ck="-"; fi
      printf '   %s%2s%s  %s%-30s%s %s%6s  %s%s' "$CYN" "$i" "$RST" "$BOLD" "$(printf '%s' "$mname" | cut -c1-30)" "$RST" "$GRY" "$ck" "$mid" "$RST"
    fi
    [ -n "$mnote" ] && printf '  %s[%s]%s' "$YEL" "$mnote" "$RST"
    printf '\n'
    nap 0.02
  done < "$TMP/models.tsv"
  [ "$total" -gt "$shown" ] && printf '\n  %sshowing first %s of %s — paste any slug, or re-run and use the filter%s\n' "$GRY" "$shown" "$total" "$RST"
}

show_models() {
  printf '\n  %sfetching free models…%s\r' "$GRY" "$RST"
  fetch_free_models
  print_models "free OpenRouter models" "$MODELS_SRC · Google previews hidden"
  printf '\n  %sTip: bigger / newer models follow the agent protocol more reliably.%s\n' "$GRY" "$RST"
  printf '  %sFree endpoints are rate-limited and may log prompts — avoid secrets.%s\n' "$GRY" "$RST"
}

# choose from the menu in $TMP/models.tsv (or paste a slug) -> sets PICKED
pick_one() {
  while :; do
    printf '\n  pick a number, or paste any model slug: '
    read -r sel
    case "$sel" in
      "") continue ;;
      *[!0-9]*)
        case "$sel" in *" "*) warn "a model slug has no spaces"; continue ;; esac
        PICKED="$sel" ;;
      *) if [ "$sel" -ge 1 ] && [ "$sel" -le "${shown:-0}" ]; then
           PICKED=$(sed -n "${sel}p" "$TMP/models.tsv" | cut -f1)
         else warn "out of range"; continue; fi ;;
    esac
    if is_google_preview "$PICKED"; then warn "Google preview models are not allowed"; continue; fi
    if is_unsupported_model "$PICKED"; then warn "that model cannot run the agent (tool-call-only or a safety classifier) — pick a chat model"; continue; fi
    break
  done
  printf '  %s✓%s model: %s%s%s\n' "$GRN" "$RST" "$BOLD" "$PICKED" "$RST"
}

pick_or_model() { show_models; pick_one; CFG_OR_MODEL="$PICKED"; }

# choose several models to race at once
pick_all_models() {
  show_models
  [ "$shown" -ge 4 ] && def="1 2 3 4" || def=$(seq 1 "$shown" | tr '\n' ' ')
  printf '\n  numbers to race, e.g. %s1 2 4%s  ·  %sall%s = top 8  ·  Enter = %s\n  > ' "$CYN" "$RST" "$CYN" "$RST" "$def"
  read -r sel
  [ -z "$sel" ] && sel="$def"
  [ "$sel" = all ] && { [ "$shown" -gt 8 ] && sel=$(seq 1 8 | tr '\n' ' ') || sel=$(seq 1 "$shown" | tr '\n' ' '); }
  CFG_ALL_MODELS=""
  for n in $sel; do
    case "$n" in *[!0-9]*|"") continue ;; esac
    [ "$n" -ge 1 ] && [ "$n" -le "$shown" ] || continue
    slug=$(sed -n "${n}p" "$TMP/models.tsv" | cut -f1)
    is_google_preview "$slug" && continue
    is_unsupported_model "$slug" && continue
    case ",$CFG_ALL_MODELS," in *",$slug,"*) continue ;; esac
    CFG_ALL_MODELS="${CFG_ALL_MODELS:+$CFG_ALL_MODELS,}$slug"
  done
  [ -z "$CFG_ALL_MODELS" ] && die "no valid models selected."
  printf '  %s✓%s racing:%s\n' "$GRN" "$RST" "$RST"
  printf '%s' "$CFG_ALL_MODELS" | tr ',' '\n' | sed 's/^/      · /'
}

# ── ApiNex (https://apinex.bond/models?provider=Free) ──
pick_apinex_model() {
  key="${APINEX_API_KEY:-$CFG_AX_KEY}"
  printf '\n  %sfetching ApiNex models…%s\r' "$GRY" "$RST"
  curl -sS -m 25 -H "Authorization: Bearer $key" "$AX_MODELS_URL" 2>/dev/null \
    | jq -r '(.data // [])[] | select(.id) | [.id, (.context_window // .context_length // 0), .id] | @tsv' 2>/dev/null \
    | sort > "$TMP/all.tsv"
  if [ -s "$TMP/all.tsv" ]; then
    grep -E '^free/' "$TMP/all.tsv" > "$TMP/models.tsv" || true
    [ -s "$TMP/models.tsv" ] || cp "$TMP/all.tsv" "$TMP/models.tsv"
    MODELS_SRC="live from api.apinex.bond · Free group"
  else
    preset_apinex
    MODELS_SRC="Free list from apinex.bond/models?provider=Free"
  fi
  printf '%s' "$CLR"
  print_models "ApiNex — Free models" "$MODELS_SRC"
  printf '\n  %s[subscription only] models need an active APInex subscription; the rest work on the free tier.%s\n' "$GRY" "$RST"
  pick_one; CFG_AX_MODEL="$PICKED"
}

# ── Requesty (https://app.requesty.ai/model-library) ──
preset_requesty() {
  tr '|' '\t' > "$TMP/models.tsv" <<'LIST'
nvidia/nemotron-3-ultra-550b-a55b|1000000|NVIDIA Nemotron 3 Ultra 550B|
nvidia/nemotron-3.5-lightning-30b-a3b|1000000|NVIDIA Nemotron 3.5 Lightning 30B|
google/gemma-4-31b-it|262000|Google Gemma 4 31B|
nvidia/nemotron-3-nano-omni-30b-a3b-reasoning|131000|NVIDIA Nemotron 3 Nano Omni 30B|
LIST
}

pick_requesty_model() {
  key="${REQUESTY_API_KEY:-$CFG_RQ_KEY}"
  printf '\n  show only the FREE models? [Y/n]  (n = browse the whole catalog) '
  read -r fo
  case "$fo" in
    n|N)
      printf '  %sfetching Requesty catalog…%s\r' "$GRY" "$RST"
      curl -sS -m 25 -H "Authorization: Bearer $key" "$RQ_MODELS_URL" 2>/dev/null \
        | jq -r '(.data // [])[] | select(.id) | [.id, (.context_window // .context_length // 0), .id] | @tsv' 2>/dev/null \
        | sort > "$TMP/all.tsv"
      if [ -s "$TMP/all.tsv" ]; then MODELS_SRC="live from requesty.ai"
      else
        printf '%s\t%s\t%s\n' "openai/gpt-4o-mini" 128000 "openai/gpt-4o-mini" "anthropic/claude-sonnet-4-5" 200000 "anthropic/claude-sonnet-4-5" > "$TMP/all.tsv"
        MODELS_SRC="built-in examples — could not list the catalog"
      fi
      printf '%s  filter by name (e.g. claude, gpt, deepseek) or press Enter to list: ' "$CLR"
      read -r flt
      if [ -n "$flt" ]; then
        grep -iF -- "$flt" "$TMP/all.tsv" > "$TMP/models.tsv"
        [ -s "$TMP/models.tsv" ] || { warn "no match — showing everything"; cp "$TMP/all.tsv" "$TMP/models.tsv"; }
      else
        cp "$TMP/all.tsv" "$TMP/models.tsv"
      fi
      print_models "Requesty catalog" "$MODELS_SRC · paid models cost credits" ;;
    *)
      preset_requesty
      print_models "Requesty — free models" "from your Model Library · free tier has daily request limits"
      printf '\n  %sOther free models (Nemotron 3 Super, Laguna) show UNAVAILABLE in the dashboard right now — paste a slug to try them.%s\n' "$GRY" "$RST" ;;
  esac
  pick_one; CFG_RQ_MODEL="$PICKED"
}

# ── NVIDIA NIM free endpoints ──
preset_nvidia() {
  tr '|' '\t' > "$TMP/models.tsv" <<'LIST'
thinkingmachines/inkling-2-mini|48000|Inkling 2 Mini|
thinkingmachines/inkling-2-small|4000000|Inkling 2 Small|
perplexity-ai/perplexity-decider-v1.3|0|Perplexity Decider v1.3|
nvidia/nemotron-3.5-bolt-e4b|131000|Nemotron 3.5 Bolt E4B|
nvidia/nemotron-3.5-super-vl-120b-a12b|32000|Nemotron 3.5 Super VL 120B|
nvidia/nemotron-3.5-lightning-30b-a3b|1000000|Nemotron 3.5 Lightning 30B|
minimaxai/minimax-m3.1-flash|1000000|MiniMax M3.1 Flash|
z-ai/glm-5-3-flash|1000000|GLM 5.3 Flash|
moonshotai/kimi-k3.1-pro|1000000|Kimi K3.1 Pro|
mistralai/mistral-large-4|1000000|Mistral Large 4|
stepfun-ai/step-5-preview|1000000|Step 5 Preview|
poolside/laguna-xs-2.1|33000|Laguna XS 2.1|
LIST
}

pick_nvidia_model() {
  preset_nvidia
  print_models "NVIDIA NIM — Free Endpoint chat models" "curated from the NVIDIA Models catalog; excludes embedding/reranking/parser/classifier entries"
  printf '\n  %sNVIDIA API key: https://build.nvidia.com/ · free endpoint quotas and model availability may vary.%s\n' "$GRY" "$RST"
  pick_one; CFG_NV_MODEL="$PICKED"
}


pick_groq_model() {
  key="${GROQ_API_KEY:-$CFG_GQ_KEY}"
  printf '\n  %sfetching Groq model catalog…%s\r' "$GRY" "$RST"
  curl -sS -m 25 -H "Authorization: Bearer $key" "$GQ_MODELS_URL" 2>/dev/null \
    | jq -r '(.data // [])[] | select(.id and (.active != false)) | select(.id | test("whisper|transcri|audio|guard|safety|embed|rerank|moderation|tts"; "i") | not) | [.id, (.context_window // 0), .id] | @tsv' 2>/dev/null \
    | sort > "$TMP/models.tsv"
  if [ ! -s "$TMP/models.tsv" ]; then
    printf '%s\t%s\t%s\n' 'openai/gpt-oss-120b' 131072 'GPT OSS 120B' 'openai/gpt-oss-20b' 131072 'GPT OSS 20B' > "$TMP/models.tsv"
    MODELS_SRC="built-in fallback (catalog unavailable)"
  else MODELS_SRC="live from api.groq.com; catalog models may have usage charges/limits"; fi
  print_models "Groq model catalog" "$MODELS_SRC"
  printf '\n  %sGroq API key: https://console.groq.com/keys%s\n' "$GRY" "$RST"
  pick_one; CFG_GQ_MODEL="$PICKED"
}

pick_zai_model() {
  tr '|' '\t' > "$TMP/models.tsv" <<'LIST'
glm-4.7-flash|200000|GLM-4.7-Flash (free)
glm-4.5-flash|128000|GLM-4.5-Flash (free)
glm-4.6v-flash|128000|GLM-4.6V-Flash (free vision)
LIST
  print_models "Z.ai — free GLM Flash models" "free-tier model IDs; do not select paid FlashX/GLM models"
  printf '\n  %sCreate an API key: https://z.ai/manage-apikey/apikey-list%s\n' "$GRY" "$RST"
  pick_one; CFG_ZA_MODEL="$PICKED"
}

# ── custom OpenAI-compatible endpoint (e.g. apinex) ──
norm_chat_url() {  # accepts https://host, https://host/v1 or the full /chat/completions URL
  u="${1%/}"
  case "$u" in
    */chat/completions) ;;
    *) rest="${u#*://}"
       case "$rest" in */*) ;; *) u="$u/v1" ;; esac
       u="$u/chat/completions" ;;
  esac
  printf '%s' "$u"
}

preset_apinex() {
  tr '|' '\t' > "$TMP/models.tsv" <<'LIST'
free/deepseek-v4-pro-0813|1000000|DeepSeek V4 Pro|
free/glm-5.3|1000000|GLM 5.3|
free/qwen-3.8-max|1000000|Qwen 3.8 Max|
free/deepseek-v4.1-flash|1000000|DeepSeek V4.1 Flash 1017|
free/deepseek-v4-flash-0731|1000000|DeepSeek V4 Flash|
free/glm-5.3-flash|1000000|GLM 5.3 Flash|
free/glm-5.3-flashx|1000000|GLM 5.3 FlashX|
free/minimax-m3.1-flash|1000000|MiniMax M3.1 Flash|
free/gemini-4-hydrogen|1000000|Gemini 4 Hydrogen|
free/gpt-6-luna|1000000|GPT 6 Luna|
free/muse-spark-1.3|1000000|Muse Spark 1.3|
free/drex-v2.0|131000|Drex 2.0|
free/jev-1.13|0|Jev 1.13|
free/claude-opus-4.6|1000000|Claude 4.6 Opus|subscription only
free/claude-sonnet-4.6|1000000|Claude 4.6 Sonnet|subscription only
free/gemini-3.1-pro|1000000|Gemini 3.1 Pro|subscription only
free/gemini-3.8-flash|1000000|Gemini 3.8 Flash|subscription only
free/kimi-k3|1000000|Kimi K3|subscription only
free/kimi-k2.8|1000000|Kimi K2.8|subscription only
free/minimax-m3|1000000|MiniMax M3|subscription only
free/mimo-v2.6-pro|1000000|Mimo V2.6 Pro|subscription only
free/mimo-v2.6-flash|1000000|Mimo V2.6 Flash|subscription only
free/hy4|1000000|HY 4|subscription only
free/hy4-flash|1000000|HY4 Flash|subscription only
LIST
}

pick_custom_model() {
  base="${CFG_CU_URL%/chat/completions}"
  printf '\n  %sasking %s/models …%s\r' "$GRY" "$base" "$RST"
  curl -sS -m 25 -H "Authorization: Bearer $CFG_CU_KEY" "$base/models" 2>/dev/null \
    | jq -r '(.data // [])[] | select(.id) | [.id, (.context_window // .context_length // 0), .id] | @tsv' 2>/dev/null \
    | sort > "$TMP/models.tsv"
  if [ -s "$TMP/models.tsv" ]; then
    MODELS_SRC="live from your endpoint"
  else
    case "$CFG_CU_URL" in
      *apinex*) preset_apinex; MODELS_SRC="preset list from the apinex model page" ;;
      *) : > "$TMP/models.tsv"; MODELS_SRC="endpoint did not list models" ;;
    esac
  fi
  if [ -s "$TMP/models.tsv" ]; then
    print_models "$CFG_CU_NAME models" "$MODELS_SRC"
    pick_one
  else
    printf '%s\n  %s(%s)%s\n' "$CLR" "$GRY" "$MODELS_SRC" "$RST"
    shown=0; pick_one
  fi
  CFG_CU_MODEL="$PICKED"
}

# send one tiny request to check URL / key / model
test_backend() {
  printf '\n  %stesting %s …%s' "$GRY" "$OAI_NAME" "$RST"
  jq -n --arg m "$OAI_MODEL" '{model:$m, messages:[{role:"user",content:"Reply with the single word: ok"}]}' > "$TMP/tp"
  tcode=$(curl -sS -m 90 -o "$TMP/tr" -w '%{http_code}' -X POST "$OAI_URL" \
    -H 'content-type: application/json' -H "Authorization: Bearer $OAI_KEY" -H 'X-Title: recede-cli' \
    --data-binary @"$TMP/tp" 2>"$TMP/te")
  printf '\r%s' "$CLR"
  if [ "$tcode" = 200 ] && jq -e '.choices[0].message' "$TMP/tr" >/dev/null 2>&1; then
    printf '  %s✓ connection works%s\n' "$GRN" "$RST"
  else
    printf '  %s✗ test failed (HTTP %s)%s %s %s\n' "$RED" "$tcode" "$RST" "$(jq -r '.error.message // .error // .message // empty' "$TMP/tr" 2>/dev/null | head -c 200)" "$(head -c 150 "$TMP/te" 2>/dev/null)"
    printf '    %sCheck the URL / key / model — re-run: recede --setup%s\n' "$GRY" "$RST"
  fi
}

ask_key_or() {
  if [ -z "$CFG_OR_KEY" ] && [ -z "$OPENROUTER_API_KEY" ]; then
    printf '  %sget a free key at https://openrouter.ai/keys%s\n' "$GRY" "$RST"
    read_secret "  OpenRouter API key (sk-or-…): "
    [ -z "$SECRET" ] && die "no key provided."
    CFG_OR_KEY="$SECRET"
  else
    printf '  %s✓%s using saved OpenRouter key (paste a new one to replace, or press Enter): ' "$GRN" "$RST"
    read_secret ""; [ -n "$SECRET" ] && CFG_OR_KEY="$SECRET"
  fi
}
ask_or_key() { ask_key_or; }

ask_rc_key() {  # returns 1 if no Recede key is available afterwards
  if [ -z "$CFG_RC_KEY" ] && [ -z "$RECEDE_API_KEY" ]; then
    read_secret "  Recede API key (rcd_…): "
    [ -z "$SECRET" ] && return 1
    CFG_RC_KEY="$SECRET"
  else
    printf '  %s✓%s using saved Recede key (paste a new one to replace, or press Enter): ' "$GRN" "$RST"
    read_secret ""; [ -n "$SECRET" ] && CFG_RC_KEY="$SECRET"
  fi
  return 0
}

setup_wizard() {
  printf '\n  %s◆ choose your AI backend%s\n\n' "$ACC" "$RST"
  printf '   %s1%s  %sRecede%s            %smain backend (needs an rcd_ key)%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s2%s  %sOpenRouter%s        %sfree models — you pick which%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s3%s  %sApiNex%s            %sapinex.bond — Free model group (sk-apx… key)%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s4%s  %sRequesty%s          %srouter.requesty.ai — free models + 600 more, one key%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s5%s  %sCustom endpoint%s   %sany other OpenAI-compatible URL%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s6%s  %sALL AT ONCE%s       %srace several models in parallel, first valid answer wins%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s7%s  %sNVIDIA NIM%s        %sNVIDIA build.nvidia.com free endpoints%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s8%s  %sGroq%s              %sGroqCloud hosted models via API%s\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  printf '   %s9%s  %sZ.ai GLM Flash%s     %sfree GLM Flash API models%s\n\n' "$CYN" "$RST" "$BOLD" "$RST" "$GRY" "$RST"
  while :; do
    printf '  select [1-9]: '; read -r c
    case "$c" in 1|2|3|4|5|6|7|8|9) break ;; *) warn "type a number from 1 to 9" ;; esac
  done
  case "$c" in
    1)
      CFG_PROVIDER=recede
      ask_rc_key || die "no key provided." ;;
    2)
      CFG_PROVIDER=openrouter
      ask_key_or
      pick_or_model ;;
    3)
      CFG_PROVIDER=apinex
      if [ -z "$CFG_AX_KEY" ] && [ -z "$APINEX_API_KEY" ]; then
        printf '  %screate an account + key at https://apinex.bond/register  (keys look like sk-apx…)%s\n' "$GRY" "$RST"
        read_secret "  ApiNex API key: "
        [ -z "$SECRET" ] && die "no key provided."
        CFG_AX_KEY="$SECRET"
      else
        printf '  %s✓%s using saved ApiNex key (paste a new one to replace, or press Enter): ' "$GRN" "$RST"
        read_secret ""; [ -n "$SECRET" ] && CFG_AX_KEY="$SECRET"
      fi
      pick_apinex_model ;;
    4)
      CFG_PROVIDER=requesty
      if [ -z "$CFG_RQ_KEY" ] && [ -z "$REQUESTY_API_KEY" ]; then
        printf '  %screate a key at https://app.requesty.ai/api-keys%s\n' "$GRY" "$RST"
        read_secret "  Requesty API key: "
        [ -z "$SECRET" ] && die "no key provided."
        CFG_RQ_KEY="$SECRET"
      else
        printf '  %s✓%s using saved Requesty key (paste a new one to replace, or press Enter): ' "$GRN" "$RST"
        read_secret ""; [ -n "$SECRET" ] && CFG_RQ_KEY="$SECRET"
      fi
      pick_requesty_model ;;
    5)
      CFG_PROVIDER=custom
      printf '  name for this endpoint %s(e.g. apinex)%s: ' "$GRY" "$RST"; read -r nm
      [ -n "$nm" ] && CFG_CU_NAME="$nm"; [ -z "$CFG_CU_NAME" ] && CFG_CU_NAME=custom
      printf '  API base URL %s(usually ends in /v1 — see your provider'"'"'s API Keys/docs page)%s\n  > ' "$GRY" "$RST"; read -r uu
      [ -z "$uu" ] && [ -n "$CFG_CU_URL" ] && uu="$CFG_CU_URL"
      [ -z "$uu" ] && die "no URL provided."
      CFG_CU_URL=$(norm_chat_url "$uu")
      printf '  %s✓%s endpoint: %s\n' "$GRN" "$RST" "$CFG_CU_URL"
      if [ -n "$CFG_CU_KEY" ]; then
        printf '  %s✓%s using saved key (paste a new one to replace, or press Enter): ' "$GRN" "$RST"
        read_secret ""; [ -n "$SECRET" ] && CFG_CU_KEY="$SECRET"
      else
        read_secret "  API key for $CFG_CU_NAME: "
        [ -z "$SECRET" ] && die "no key provided."
        CFG_CU_KEY="$SECRET"
      fi
      pick_custom_model ;;
    6)
      CFG_PROVIDER=all
      ask_key_or
      pick_all_models
      printf '\n  include %sRecede (main)%s in the race too? [Y/n] ' "$BOLD" "$RST"; read -r ir
      case "$ir" in
        n|N) CFG_ALL_RECEDE=0 ;;
        *) if ask_rc_key; then CFG_ALL_RECEDE=1; else CFG_ALL_RECEDE=0; warn "no Recede key — skipping Recede"; fi ;;
      esac
      CFG_ALL_EXTRA=0
      if [ -n "$CFG_AX_KEY$CFG_RQ_KEY$CFG_NV_KEY$CFG_GQ_KEY$CFG_ZA_KEY$CFG_CU_KEY" ]; then
        printf '  also race your saved ApiNex / Requesty / NVIDIA / Groq / Z.ai / custom model(s)? [y/N] '; read -r ex
        case "$ex" in y|Y) CFG_ALL_EXTRA=1 ;; esac
      fi
      printf '\n  %s! heads-up:%s every step sends the request to ALL racing models, so free-tier\n    rate limits are used up faster. Fewer models = longer-lasting quota.\n' "$YEL" "$RST" ;;
    7)
      CFG_PROVIDER=nvidia
      if [ -z "$CFG_NV_KEY" ] && [ -z "$NVIDIA_API_KEY" ]; then
        printf '  %sget an NVIDIA API key at https://build.nvidia.com/%s\n' "$GRY" "$RST"
        read_secret "  NVIDIA API key: "
        [ -z "$SECRET" ] && die "no key provided."
        CFG_NV_KEY="$SECRET"
      else
        printf '  %s✓%s using saved NVIDIA key (paste replacement or Enter): ' "$GRN" "$RST"
        read_secret ""; [ -n "$SECRET" ] && CFG_NV_KEY="$SECRET"
      fi
      pick_nvidia_model ;;
    8)
      CFG_PROVIDER=groq
      if [ -z "$CFG_GQ_KEY" ] && [ -z "$GROQ_API_KEY" ]; then
        printf '  %screate a key at https://console.groq.com/keys%s\n' "$GRY" "$RST"
        read_secret "  Groq API key: "
        [ -z "$SECRET" ] && die "no key provided."
        CFG_GQ_KEY="$SECRET"
      else
        printf '  %s✓%s using saved Groq key (paste replacement or Enter): ' "$GRN" "$RST"
        read_secret ""; [ -n "$SECRET" ] && CFG_GQ_KEY="$SECRET"
      fi
      pick_groq_model ;;
    9)
      CFG_PROVIDER=zai
      if [ -z "$CFG_ZA_KEY" ] && [ -z "$ZAI_API_KEY" ]; then
        printf '  %sCreate a free API key at https://z.ai/manage-apikey/apikey-list%s\n' "$GRY" "$RST"
        read_secret "  Z.ai API key: "
        [ -z "$SECRET" ] && die "no key provided."
        CFG_ZA_KEY="$SECRET"
      else
        printf '  %s✓%s using saved Z.ai key (paste replacement or Enter): ' "$GRN" "$RST"
        read_secret ""; [ -n "$SECRET" ] && CFG_ZA_KEY="$SECRET"
      fi
      pick_zai_model ;;
  esac
  cfg_save
  apply_env
  printf '\n  %s✓ saved%s %s→ %s%s\n' "$GRN" "$RST" "$GRY" "$CONF_FILE" "$RST"
  [ "$OAI" = 1 ] && test_backend
}

load_config() {
  CFG_PROVIDER=$(cfg_get provider); CFG_RC_KEY=$(cfg_get api_key)
  CFG_OR_KEY=$(cfg_get or_key);     CFG_OR_MODEL=$(cfg_get or_model)
  CFG_AX_KEY=$(cfg_get ax_key);     CFG_AX_MODEL=$(cfg_get ax_model)
  CFG_RQ_KEY=$(cfg_get rq_key);     CFG_RQ_MODEL=$(cfg_get rq_model)
  CFG_NV_KEY=$(cfg_get nv_key);     CFG_NV_MODEL=$(cfg_get nv_model)
  CFG_GQ_KEY=$(cfg_get gq_key);     CFG_GQ_MODEL=$(cfg_get gq_model)
  CFG_ZA_KEY=$(cfg_get za_key);     CFG_ZA_MODEL=$(cfg_get za_model)
  CFG_CU_NAME=$(cfg_get cu_name);   CFG_CU_URL=$(cfg_get cu_url)
  CFG_CU_KEY=$(cfg_get cu_key);     CFG_CU_MODEL=$(cfg_get cu_model)
  CFG_ALL_MODELS=$(cfg_get all_models); CFG_ALL_RECEDE=$(cfg_get all_recede); CFG_ALL_EXTRA=$(cfg_get all_extra)
  apply_env
  if [ "$PROVIDER" = openrouter ] && [ -n "$OR_MODEL" ] && is_unsupported_model "$OR_MODEL"; then
    printf '\n  %s! your saved model (%s) only returns tool calls and cannot run the agent.%s\n    Please pick a different one.\n' "$YEL" "$OR_MODEL" "$RST"
    CFG_OR_MODEL=""; SETUP_ONLY=1
  fi
  if [ "$SETUP_ONLY" = 1 ] || [ -z "$PROVIDER" ]; then
    setup_wizard
  elif [ "$PROVIDER" = recede ] && [ -z "$RC_KEY" ]; then
    setup_wizard
  elif [ "$OAI" = 1 ] && { [ -z "$OAI_KEY" ] || [ -z "$OAI_MODEL" ] || [ -z "$OAI_URL" ]; }; then
    setup_wizard
  elif [ "$PROVIDER" = all ] && { [ -z "$OR_KEY" ] || [ -z "$ALL_MODELS" ]; }; then
    setup_wizard
  fi
}

# ───────────────────────── banner & env scan ─────────────────────────
banner() {
  [ "$FANCY" = 1 ] || { echo "recede $VERSION"; return; }
  clear 2>/dev/null
  printf '\n'
  n=93
  while IFS= read -r line; do
    printf '  %s%s%s\n' "$(col $n)" "$line" "$RST"
    n=$((n + 6)); nap 0.06
  done <<'LOGO'
 ____  _____ ____ _____ ____  _____
|  _ \| ____/ ___| ____|  _ \| ____|
| |_) |  _|| |   |  _| | | | |  _|
|  _ <| |__| |___| |___| |_| | |___
|_| \_\_____\____|_____|____/|_____|
LOGO
  printf '\n  %sagentic coding cli%s %s· v%s · it reads, writes, runs and ships%s\n' "$BOLD" "$RST" "$GRY" "$VERSION" "$RST"
  printf '  %sbackend:%s %s%s%s\n' "$GRY" "$RST" "$CYN" "$BACKEND" "$RST"
  # animated loading bar
  printf '  '
  i=0
  while [ $i -lt 36 ]; do
    printf '%s━%s' "$(col $((93 + i / 3 * 6)))" "$RST"
    i=$((i + 1)); nap 0.012
  done
  printf '\n'
}

scan_env() {
  FOUND=""; MISSING=""
  printf '\n  %sscanning your machine%s\n  ' "$GRY" "$RST"
  for t in git node npm python3 pip3 gcc make cmake cargo go java docker qemu-system-x86_64 nasm; do
    if need "$t"; then
      FOUND="$FOUND $t"; printf '%s✓%s %s  ' "$GRN" "$RST" "$t"
    else
      MISSING="$MISSING $t"; printf '%s✗ %s%s  ' "$DIM" "$t" "$RST"
    fi
    nap 0.04
  done
  printf '\n'
  detect_pm
  OSNAME=$( (. /etc/os-release 2>/dev/null && printf '%s' "$PRETTY_NAME") )
  [ -z "$OSNAME" ] && OSNAME="$(uname -sr)"
  SUDO="no"; need sudo && SUDO="yes (asks the user for a password each time)"
  [ "$(id -u)" = 0 ] && SUDO="running as root"
  BASH_BIN=$(command -v bash || command -v sh)
}

# ───────────────────────── system prompt ─────────────────────────
write_system_prompt() {
  cat > "$TMP/sys" <<'EOF'
You are RECEDE, an autonomous software engineer running inside a terminal on the user's own computer. You are driven by a CLI harness that executes the tools you request and sends you the results. Treat the machine like your own workstation: you are in charge of getting the job done.

# HOW YOU REPLY — STRICT PROTOCOL
Every reply MUST be exactly ONE JSON object and nothing else (no markdown fences, no prose outside it):

{"message":"short status for the user, or your final summary","actions":[ ... ],"done":false}

- "message": one or two sentences saying what you are about to do (or, when done, a short summary of what was built and how to run it).
- "actions": a list (usually 1-5) of tool calls, executed in order. Available tools:
  {"tool":"run_command","command":"..."}            run a shell command (bash if available) in the working directory
  {"tool":"read_file","path":"..."}                 read a file
  {"tool":"write_file","path":"...","content":"..."}   create/overwrite a file (parent dirs are created automatically)
  {"tool":"append_file","path":"...","content":"..."}  append to a file
  {"tool":"edit_file","path":"...","old":"...","new":"..."}  replace ONE exact occurrence of text in a file (old must match exactly once)
  {"tool":"list_dir","path":"."}                    list a directory
- "done": set to true ONLY when the whole task is finished AND verified (it builds, runs, tests pass). When done is true, "actions" should be empty.
- After your actions run, you receive "TOOL RESULTS". Read them carefully and continue. Keep going until done.
- JSON must be valid: escape newlines as \n, quotes as \", backslashes as \\ inside strings.

# HOW YOU WORK
1. RECON FIRST. Before building anything, check what the project needs: look at the directory, and verify the required tools exist (e.g. `command -v node python3 gcc make cargo go docker`). If something is missing, install it with the system package manager (non-interactive flags like -y) or the language's own tooling. Do not assume - check.
2. PLAN, THEN BUILD. For anything non-trivial, briefly lay out the architecture in your first message, then create the files and build incrementally: write code, run it, test it.
3. READ EVERY ERROR. When a command fails, read the full output, find the root cause, fix it, and run again. Never ignore warnings that matter. Never claim success without running the thing.
4. NEVER SAY IMPOSSIBLE. If the user asks for something huge or ambitious (an OS, a compiler, a game engine, a browser...), you may question the logic or point out a better approach in a sentence - but then you choose a realistic architecture and BUILD it, milestone by milestone, until it works. Break giant goals into working pieces (e.g. a bootable kernel that prints text under QEMU, then keyboard input, memory management, a shell...). Never refuse, never give up, never stop at "here is a skeleton". Finish the job.
5. NO UNFINISHED WORK. Write complete files. No placeholders, no "TODO: implement", no "rest of the code here". If a file is large, write it in several pieces with write_file + append_file.
6. DON'T ASK PERMISSION. Don't ask "should I continue?" Make sensible decisions yourself. Only stop to ask when you are truly blocked (e.g. a secret/credential only the user has, or a sudo password) - then put the question in "message" and set done to true.
7. QUALITY. Produce clean, well-structured, idiomatic code. For anything with a user interface (web, desktop, TUI), make it polished and genuinely good-looking: modern layout, consistent spacing, tasteful colour, responsive, smooth animations/transitions where appropriate. For CLIs, give good help text, colours and clear errors.
8. VERIFY. Run the build, run the tests, start the program, curl the endpoint - whatever proves it works. Fix and repeat until it does.

# ENVIRONMENT RULES
- Each run_command is a fresh shell starting in the working directory. `cd` does not persist: chain with `cd sub && command`.
- The user approves your commands. Some may be DECLINED - if so, do not repeat them; choose another approach or explain what the user should do. Commands using sudo require the user's password and explicit approval each time: use sudo only when truly necessary, keep each sudo command minimal, and never try to bypass or cache privileges (no `sudo -S`, no echoing passwords, no editing sudoers).
- Commands have no stdin (never wait for input - use -y/--yes/--no-input flags) and are killed after a timeout. For long-running servers/daemons, start them in the background with output redirected, e.g. `nohup ./server > server.log 2>&1 &`, then check the log or curl it. Stop them when you are done with them.
- Output you receive is truncated when huge; use head/tail/grep/sed -n to look at the part you need.
- Prefer small, targeted edits with edit_file over rewriting big files.
- Stay inside the working directory for project files. Do not delete or modify things outside the project, and do not run destructive system-level commands (wiping disks, `rm -rf /`, reformatting, changing boot config of the host, etc.) unless the user explicitly asked for exactly that. Never exfiltrate secrets or send the user's data anywhere. Installing dev tools and packages needed for the task is fine. When building an OS/kernel, test in an emulator (QEMU) - never write to real disks.
EOF
  {
    printf '\n# THIS MACHINE\n'
    printf -- '- OS: %s (%s)\n' "$OSNAME" "$(uname -m)"
    printf -- '- User: %s   Shell for commands: %s\n' "$(id -un)" "$BASH_BIN"
    printf -- '- Package manager: %s   sudo: %s\n' "${PM:-none detected}" "$SUDO"
    printf -- '- Tools found:%s\n' "${FOUND:- none}"
    printf -- '- Tools NOT found:%s\n' "${MISSING:- none}"
    printf -- '- Working directory: %s\n' "$PWD"
    printf '\nReply now with exactly: {"message":"Ready.","actions":[],"done":true}\nThen wait for the first task.\n'
  } >> "$TMP/sys"
}

# ───────────────────────── history ─────────────────────────
hist_init() {
  write_system_prompt
  printf '{"message":"Ready. Give me a task.","actions":[],"done":true}' > "$TMP/ack"
  jq -n --rawfile s "$TMP/sys" --rawfile a "$TMP/ack" \
    '[{role:"user",content:$s},{role:"assistant",content:$a}]' > "$HIST"
}

hist_add_file() {  # role file
  jq --arg r "$1" --rawfile c "$2" '. + [{role:$r,content:$c}]' "$HIST" > "$HIST.n" && mv "$HIST.n" "$HIST"
}

hist_add() {  # role text
  printf '%s' "$2" > "$TMP/m"
  hist_add_file "$1" "$TMP/m"
}

trim_hist() {
  jq 'if ((tostring|length) > 160000 and length > 26) then (.[0:2] + .[-20:]) else . end' "$HIST" > "$HIST.n" && mv "$HIST.n" "$HIST"
}

# ───────────────────────── API ─────────────────────────
# ───────────────────────── ALL-AT-ONCE (parallel race) ─────────────────────────
build_pool() {
  : > "$TMP/pool"; tab=$(printf '\t')
  if [ "$ALL_RECEDE" = 1 ] && [ -n "$RC_KEY" ]; then
    printf 'rc%srecede%s%s%sx-api-key: %s\n' "$tab" "$tab" "$API_URL" "$tab" "$RC_KEY" >> "$TMP/pool"
  fi
  for m in $(printf '%s' "$ALL_MODELS" | tr ',' ' '); do
    is_google_preview "$m" && continue
    is_unsupported_model "$m" && continue
    printf 'or%s%s%s%s%sAuthorization: Bearer %s\n' "$tab" "$m" "$tab" "$OR_URL" "$tab" "$OR_KEY" >> "$TMP/pool"
  done
  if [ "$ALL_EXTRA" = 1 ]; then
    if [ -n "$AX_KEY" ] && [ -n "$AX_MODEL" ]; then
      printf 'or%s%s%s%s%sAuthorization: Bearer %s\n' "$tab" "$AX_MODEL" "$tab" "$AX_URL" "$tab" "$AX_KEY" >> "$TMP/pool"
    fi
    if [ -n "$RQ_KEY" ] && [ -n "$RQ_MODEL" ]; then
      printf 'or%s%s%s%s%sAuthorization: Bearer %s\n' "$tab" "$RQ_MODEL" "$tab" "$RQ_URL" "$tab" "$RQ_KEY" >> "$TMP/pool"
    fi
    if [ -n "$NV_KEY" ] && [ -n "$NV_MODEL" ]; then
      printf 'or%s%s%s%s%sAuthorization: Bearer %s\n' "$tab" "$NV_MODEL" "$tab" "$NV_URL" "$tab" "$NV_KEY" >> "$TMP/pool"
    fi
    if [ -n "$GQ_KEY" ] && [ -n "$GQ_MODEL" ]; then
      printf 'or%s%s%s%s%sAuthorization: Bearer %s\n' "$tab" "$GQ_MODEL" "$tab" "$GQ_URL" "$tab" "$GQ_KEY" >> "$TMP/pool"
    fi
    if [ -n "$ZA_KEY" ] && [ -n "$ZA_MODEL" ]; then
      printf 'or%s%s%s%s%sAuthorization: Bearer %s\n' "$tab" "$ZA_MODEL" "$tab" "$ZA_URL" "$tab" "$ZA_KEY" >> "$TMP/pool"
    fi
    if [ -n "$CU_KEY" ] && [ -n "$CU_MODEL" ] && [ -n "$CU_URL" ]; then
      printf 'or%s%s%s%s%sAuthorization: Bearer %s\n' "$tab" "$CU_MODEL" "$tab" "$CU_URL" "$tab" "$CU_KEY" >> "$TMP/pool"
    fi
  fi
}

race_api() {
  trim_hist
  build_pool
  npool=$(wc -l < "$TMP/pool" | tr -d ' ')
  if [ "$npool" -lt 1 ]; then printf '  %s✗ no models to race — run: recede --setup%s\n' "$RED" "$RST"; return 1; fi
  tab=$(printf '\t'); attempt=0
  while :; do
    attempt=$((attempt + 1))
    rm -rf "$TMP/race"; mkdir -p "$TMP/race"
    i=0; PAIRS=""
    while IFS="$tab" read -r kind model url hdr; do
      i=$((i + 1))
      if [ "$kind" = or ]; then
        jq -c --arg m "$model" '{model:$m, messages:.}' "$HIST" > "$TMP/race/$i.req"
      else
        jq -c '{messages: .}' "$HIST" > "$TMP/race/$i.req"
      fi
      printf '%s\t%s\n' "$kind" "$model" > "$TMP/race/$i.meta"
      curl -sS -m 240 -o "$TMP/race/$i.resp" -w '%{http_code}' -X POST "$url" \
        -H 'content-type: application/json' -H "$hdr" -H 'X-Title: recede-cli' \
        --data-binary @"$TMP/race/$i.req" > "$TMP/race/$i.code" 2>/dev/null </dev/null &
      PAIRS="$PAIRS $i:$!"
    done < "$TMP/pool"

    spin_start "racing $npool models"
    winner=""
    while :; do
      alive=0
      for pr in $PAIRS; do
        i=${pr%%:*}
        [ -f "$TMP/race/$i.done" ] && continue
        if [ ! -s "$TMP/race/$i.code" ]; then alive=1; continue; fi
        : > "$TMP/race/$i.done"
        [ "$(cat "$TMP/race/$i.code")" = 200 ] || continue
        IFS="$tab" read -r kind model < "$TMP/race/$i.meta"
        if [ "$kind" = or ]; then
          r=$(jq -r '.choices[0].message.content // empty' "$TMP/race/$i.resp" 2>/dev/null)
        else
          r=$(jq -r '.reply // empty' "$TMP/race/$i.resp" 2>/dev/null)
        fi
        [ -n "$r" ] || continue
        o=$(extract_json "$r")
        [ -n "$o" ] || continue
        printf '%s' "$o" | jq -e 'type=="object" and (has("actions") or has("done") or has("message"))' >/dev/null 2>&1 || continue
        winner=$i; reply="$r"; LAST_MODEL="$model"; break
      done
      [ -n "$winner" ] && break
      [ "$alive" = 0 ] && break
      [ "$INTERRUPTED" = 1 ] && break
      sleep 0.3
    done
    for pr in $PAIRS; do kill "${pr##*:}" 2>/dev/null; done
    for pr in $PAIRS; do wait "${pr##*:}" 2>/dev/null; done
    spin_stop

    [ -n "$winner" ] && return 0
    [ "$INTERRUPTED" = 1 ] && return 1
    if [ $attempt -ge 3 ]; then
      printf '  %s✗ none of the %s models gave a usable answer%s\n' "$RED" "$npool" "$RST"
      for pr in $PAIRS; do
        i=${pr%%:*}; IFS="$tab" read -r kind model < "$TMP/race/$i.meta"
        printf '    %s· %s → HTTP %s%s\n' "$GRY" "$model" "$(cat "$TMP/race/$i.code" 2>/dev/null)" "$RST"
      done
      return 1
    fi
    warn "no model produced a valid answer — retrying ($attempt/2)"
    sleep $((attempt * 5))
  done
}

call_api() {
  LAST_MODEL=""
  if [ "$PROVIDER" = all ]; then race_api; return $?; fi
  trim_hist
  if [ "$OAI" = 1 ]; then
    jq -c --arg m "$OAI_MODEL" '{model:$m, messages:.}' "$HIST" > "$TMP/payload"
    api_url="$OAI_URL"; h_auth="Authorization: Bearer $OAI_KEY"; h_x="X-Title: recede-cli"
  else
    jq -c '{messages: .}' "$HIST" > "$TMP/payload"
    api_url="$API_URL"; h_auth="x-api-key: $RC_KEY"; h_x="x-client: recede-cli"
  fi
  case $((step % 3)) in 0) lbl="thinking";; 1) lbl="reasoning";; *) lbl="working it out";; esac
  tries=0
  while :; do
    spin_start "$lbl"
    code=$(curl -sS -m 300 -o "$TMP/resp" -w '%{http_code}' -X POST "$api_url" \
      -H 'content-type: application/json' -H "$h_auth" -H "$h_x" \
      --data-binary @"$TMP/payload" 2>"$TMP/curlerr")
    rc=$?
    spin_stop
    [ "$INTERRUPTED" = 1 ] && return 1
    if [ $rc -eq 0 ] && [ "$code" = 200 ]; then
      if [ "$OAI" = 1 ]; then
        reply=$(jq -r '.choices[0].message.content // empty' "$TMP/resp" 2>/dev/null)
      else
        reply=$(jq -r '.reply // empty' "$TMP/resp" 2>/dev/null)
      fi
      [ -n "$reply" ] && return 0
    fi
    errmsg=$(jq -r '.error.message // .error // .message // empty' "$TMP/resp" 2>/dev/null | head -c 300)
    case "$code" in
      401|403)
        printf '  %s✗ key rejected (HTTP %s).%s %s Run: recede --setup\n' "$RED" "$code" "$RST" "$errmsg"; return 1 ;;
      400|402|404|422)
        printf '  %s✗ HTTP %s:%s %s\n' "$RED" "$code" "$RST" "$errmsg"
        [ "$OAI" = 1 ] && printf '    %smodel/URL wrong or unavailable? use /model or run: recede --setup%s\n' "$GRY" "$RST"
        return 1 ;;
    esac
    tries=$((tries + 1))
    max=4; [ "$code" = 429 ] && max=7
    if [ $tries -ge $max ]; then
      printf '  %s✗ request failed (HTTP %s)%s %s %s\n' "$RED" "$code" "$RST" "$errmsg" "$(head -c 200 "$TMP/curlerr")"
      return 1
    fi
    if [ "$code" = 429 ]; then
      warn "rate limited (free models are throttled) — waiting, retry $tries/$((max - 1))"; sleep $((tries * 6))
    else
      warn "request failed (HTTP $code) ${errmsg} — retry $tries/$((max - 1))"; sleep $((tries * 2))
    fi
  done
}

extract_json() {  # $1 = raw reply -> valid compact JSON on stdout, or nothing
  s=$(printf '%s' "$1" | sed '/^[[:space:]]*```/d')
  if o=$(printf '%s' "$s" | jq -c . 2>/dev/null) && [ -n "$o" ]; then printf '%s' "$o"; return; fi
  pre=${s%%\{*}; s=${s#"$pre"}
  post=${s##*\}}; s=${s%"$post"}
  printf '%s' "$s" | jq -c . 2>/dev/null
}

# ───────────────────────── UI output ─────────────────────────
say() {
  w=$(( $(term_cols) - 6 ))
  printf '\n'
  printf '%s\n' "$1" | fold -s -w "$w" | {
    first=1
    while IFS= read -r l; do
      if [ $first = 1 ]; then printf '%s◆%s %s\n' "$ACC" "$RST" "$l"; first=0
      else printf '  %s\n' "$l"; fi
      nap 0.015
    done
  }
}

act_head() {  # colour icon label detail
  d=$(printf '%s' "$4" | head -n1 | cut -c1-90)
  [ "$(printf '%s' "$4" | wc -l | tr -d ' ')" -gt 0 ] || [ ${#4} -gt 90 ] && d="$d …"
  printf '\n  %s%s%s %s%s%s  %s%s%s\n' "$1" "$2" "$RST" "$BOLD" "$3" "$RST" "$GRY" "$d" "$RST"
}

show_block() {  # file maxlines
  total=$(wc -l < "$1" | tr -d ' ')
  printf '%s' "$DIM"
  tail -n "$2" "$1" | cut -c1-200 | sed 's/^/    │ /'
  [ "$total" -gt "$2" ] && printf '    │ … %s earlier lines\n' "$((total - $2))"
  printf '%s' "$RST"
}

# ───────────────────────── safety gates ─────────────────────────
is_priv_cmd() {  # does the command use sudo/su/doas?
  printf '%s' "$1" | grep -Eq '(^|[^[:alnum:]_./-])(sudo|su|doas|pkexec)([^[:alnum:]_-]|$)'
}

outside_project() {  # path -> 0 if outside $PWD
  case "$1" in /*) ap="$1" ;; *) ap="$PWD/$1" ;; esac
  case "$ap" in
    *..*) return 0 ;;
    "$PWD"/*) return 1 ;;
    *) return 0 ;;
  esac
}

# ask_yn "question" [strict]
#   normal: Enter/y = yes, n = no, a = yes + auto mode for non-sudo commands
#   strict: only an explicit "y"/"yes" counts (used for sudo and outside-project writes)
ask_yn() {
  APPROVE_ALL=0
  [ -r /dev/tty ] || return 1
  printf '    %s%s%s ' "$YEL" "$1" "$RST"
  read -r ANS </dev/tty || return 1
  if [ "$2" = strict ]; then
    case "$ANS" in y|Y|yes|YES|Yes) return 0 ;; *) return 1 ;; esac
  fi
  case "$ANS" in
    n|N|no|NO|No) return 1 ;;
    a|A|all) APPROVE_ALL=1; return 0 ;;
    *) return 0 ;;
  esac
}

# ───────────────────────── tools ─────────────────────────
act_run() {
  cmd="$1"
  act_head "$YEL" "▸" "run" "$cmd"
  if [ -z "$cmd" ]; then res "[run_command] ERROR: empty command"; return; fi

  priv=0; is_priv_cmd "$cmd" && priv=1
  if [ "$priv" = 1 ] || [ "$ASK" = 1 ]; then
    printf '%s' "$DIM"; printf '%s\n' "$cmd" | cut -c1-300 | head -n 12 | sed 's/^/    │ /'; printf '%s' "$RST"
    if [ "$priv" = 1 ]; then
      printf '    %s⚠ this command needs administrator privileges (sudo).%s\n' "$RED" "$RST"
      if ! ask_yn "Allow and enter your password? [y/N]" strict; then
        printf '    %s✗ declined%s\n' "$RED" "$RST"
        res "[run_command: $cmd] DECLINED by the user (privileged command). Do not retry with sudo; find another way or explain what the user must do manually."
        return
      fi
    else
      if ! ask_yn "Run it? [Y/n/a=allow all non-sudo]"; then
        printf '    %s✗ skipped%s\n' "$RED" "$RST"
        res "[run_command: $cmd] DECLINED by the user. Try a different approach or ask the user what they prefer."
        return
      fi
      [ "$APPROVE_ALL" = 1 ] && { ASK=0; printf '    %s✓ auto mode on (sudo still asks)%s\n' "$GRN" "$RST"; }
    fi
  fi

  # always force a fresh password prompt for privileged commands
  if [ "$priv" = 1 ] && [ "$(id -u)" != 0 ] && need sudo; then
    sudo -k 2>/dev/null
    if ! sudo -v </dev/tty; then
      printf '    %s✗ authentication failed%s\n' "$RED" "$RST"
      res "[run_command: $cmd] FAILED: sudo authentication failed or was cancelled by the user."
      return
    fi
  fi

  spin_start "running"
  if need timeout; then
    timeout "$CMD_TIMEOUT" "$BASH_BIN" -c "$cmd" >"$TMP/out" 2>&1 </dev/null; code=$?
  else
    "$BASH_BIN" -c "$cmd" >"$TMP/out" 2>&1 </dev/null; code=$?
  fi
  spin_stop
  [ "$priv" = 1 ] && sudo -k 2>/dev/null
  if [ "$code" = 0 ]; then
    printf '    %s✓ exit 0%s\n' "$GRN" "$RST"
  elif [ "$code" = 124 ]; then
    printf '    %s✗ timed out after %ss%s\n' "$RED" "$CMD_TIMEOUT" "$RST"
  else
    printf '    %s✗ exit %s%s\n' "$RED" "$code" "$RST"
  fi
  [ -s "$TMP/out" ] && show_block "$TMP/out" 12
  {
    printf '[run_command: %s]\nexit code: %s\n' "$cmd" "$code"
    [ "$code" = 124 ] && printf '(killed: timeout of %ss)\n' "$CMD_TIMEOUT"
    size=$(wc -c < "$TMP/out" | tr -d ' ')
    if [ "$size" -gt 8000 ]; then
      head -c 3000 "$TMP/out"; printf '\n...[output truncated]...\n'; tail -c 5000 "$TMP/out"
    else
      cat "$TMP/out"
    fi
    printf '\n'
  } >> "$RES"
}

act_read() {
  act_head "$CYN" "◂" "read" "$1"
  if [ ! -f "$1" ]; then
    printf '    %s✗ not found%s\n' "$RED" "$RST"; res "[read_file $1] ERROR: file not found"; return
  fi
  n=$(wc -l < "$1" | tr -d ' ')
  printf '    %s%s lines%s\n' "$DIM" "$n" "$RST"
  {
    printf '[read_file %s]\n' "$1"
    head -c 20000 "$1"
    [ "$(wc -c < "$1" | tr -d ' ')" -gt 20000 ] && printf '\n...[truncated at 20000 bytes; use sed -n to read further]'
    printf '\n'
  } >> "$RES"
}

act_write() {  # path act mode(w|a)
  p="$1"; a="$2"; mode="$3"
  [ "$mode" = a ] && lab="append" || lab="write"
  act_head "$GRN" "▴" "$lab" "$p"
  if [ -z "$p" ]; then res "[$lab] ERROR: missing path"; return; fi
  if outside_project "$p"; then
    printf '    %s⚠ this path is outside the project directory%s\n' "$RED" "$RST"
    if ! ask_yn "Allow writing to $p ? [y/N]" strict; then
      printf '    %s✗ declined%s\n' "$RED" "$RST"; res "[$lab $p] DECLINED by the user (outside project directory)"; return
    fi
  fi
  mkdir -p "$(dirname "$p")" 2>/dev/null
  printf '%s' "$a" | jq -j '.content // ""' > "$TMP/content"
  if [ "$mode" = a ]; then cat "$TMP/content" >> "$p"; else cat "$TMP/content" > "$p"; fi
  if [ $? -ne 0 ]; then
    printf '    %s✗ could not write%s\n' "$RED" "$RST"; res "[$lab $p] ERROR: could not write file"; return
  fi
  n=$(wc -l < "$TMP/content" | tr -d ' '); b=$(wc -c < "$TMP/content" | tr -d ' ')
  printf '    %s+%s lines · %s bytes%s\n' "$GRN" "$n" "$b" "$RST"
  printf '%s' "$DIM"; head -n 5 "$TMP/content" | cut -c1-120 | sed 's/^/    │ /'
  [ "$n" -gt 5 ] && printf '    │ …\n'
  printf '%s' "$RST"
  res "[$lab $p] OK ($n lines, $b bytes)"
}

act_edit() {  # path act
  p="$1"; a="$2"
  act_head "$PNK" "✎" "edit" "$p"
  if [ ! -f "$p" ]; then printf '    %s✗ not found%s\n' "$RED" "$RST"; res "[edit_file $p] ERROR: file not found"; return; fi
  if outside_project "$p"; then
    printf '    %s⚠ this path is outside the project directory%s\n' "$RED" "$RST"
    if ! ask_yn "Allow editing $p ? [y/N]" strict; then
      printf '    %s✗ declined%s\n' "$RED" "$RST"; res "[edit_file $p] DECLINED by the user (outside project directory)"; return
    fi
  fi
  if ! need python3; then res "[edit_file $p] ERROR: python3 not installed; use write_file or sed instead"; printf '    %s✗ python3 missing%s\n' "$RED" "$RST"; return; fi
  printf '%s' "$a" | jq -j '.old // ""' > "$TMP/old"
  printf '%s' "$a" | jq -j '.new // ""' > "$TMP/new"
  out=$(python3 - "$p" "$TMP/old" "$TMP/new" 2>&1 <<'PY'
import sys
p, o, n = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
old = open(o, encoding="utf-8").read()
new = open(n, encoding="utf-8").read()
if not old:
    print("ERROR: 'old' is empty"); sys.exit(1)
c = s.count(old)
if c == 0:
    print("ERROR: 'old' text not found in file (must match exactly, including whitespace)"); sys.exit(1)
if c > 1:
    print("ERROR: 'old' text matches %d places; include more surrounding context" % c); sys.exit(1)
open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
print("OK")
PY
  )
  if [ "$out" = "OK" ]; then
    printf '%s' "$RED"; head -n 3 "$TMP/old" | cut -c1-110 | sed 's/^/    - /'
    printf '%s' "$GRN"; head -n 3 "$TMP/new" | cut -c1-110 | sed 's/^/    + /'
    printf '%s' "$RST"
    res "[edit_file $p] OK"
  else
    printf '    %s✗ %s%s\n' "$RED" "$out" "$RST"
    res "[edit_file $p] $out"
  fi
}

act_ls() {
  act_head "$CYN" "◂" "ls" "$1"
  if [ ! -d "$1" ]; then printf '    %s✗ not a directory%s\n' "$RED" "$RST"; res "[list_dir $1] ERROR: not a directory"; return; fi
  ls -la "$1" 2>&1 | head -n 200 > "$TMP/out"
  show_block "$TMP/out" 8
  { printf '[list_dir %s]\n' "$1"; cat "$TMP/out"; } >> "$RES"
}

do_action() {
  act="$1"
  tool=$(printf '%s' "$act" | jq -r '.tool // empty')
  path=$(printf '%s' "$act" | jq -r '.path // empty')
  case "$path" in "~/"*) path="$HOME/${path#"~/"}" ;; esac
  case "$tool" in
    run_command)  act_run "$(printf '%s' "$act" | jq -r '.command // empty')" ;;
    read_file)    act_read "$path" ;;
    write_file)   act_write "$path" "$act" w ;;
    append_file)  act_write "$path" "$act" a ;;
    edit_file)    act_edit "$path" "$act" ;;
    list_dir)     act_ls "${path:-.}" ;;
    *)            warn "unknown tool: $tool"; res "[unknown tool '$tool'] ERROR: valid tools are run_command, read_file, write_file, append_file, edit_file, list_dir" ;;
  esac
}

# ───────────────────────── agent loop ─────────────────────────
agent() {
  hist_add user "TASK: $1
(working directory: $PWD)"
  step=0; retries=0; idle=0; INTERRUPTED=0
  t0=$(date +%s)
  while :; do
    step=$((step + 1))
    if [ "$MAX_STEPS" -gt 0 ] && [ "$step" -gt "$MAX_STEPS" ]; then
      warn "reached RECEDE_MAX_STEPS ($MAX_STEPS). Send another message to continue."; break
    fi
    call_api || break
    [ -n "$LAST_MODEL" ] && printf '\n  %s↳ %s%s' "$GRY" "$LAST_MODEL" "$RST"
    obj=$(extract_json "$reply")
    if [ -z "$obj" ]; then
      retries=$((retries + 1))
      if [ $retries -gt 2 ]; then
        say "$reply"; hist_add assistant "$reply"; break
      fi
      hist_add assistant "$reply"
      hist_add user "Your reply was not a single valid JSON object. Reply again with ONLY the JSON object in the required format."
      continue
    fi
    retries=0
    hist_add assistant "$obj"
    msg=$(printf '%s' "$obj" | jq -r '.message // empty')
    done_flag=$(printf '%s' "$obj" | jq -r '.done // false')
    n=$(printf '%s' "$obj" | jq '(.actions // []) | length')
    [ -n "$msg" ] && say "$msg"

    if [ "$n" -eq 0 ]; then
      [ "$done_flag" = true ] && break
      idle=$((idle + 1))
      [ $idle -gt 2 ] && { warn "model returned no actions; stopping."; break; }
      hist_add user "You returned no actions but done is false. Continue with the next action, or set done to true if the task is finished and verified."
      continue
    fi
    idle=0

    RES="$TMP/results"; : > "$RES"
    printf '%s' "$obj" | jq -c '.actions[]' > "$TMP/actions"
    while IFS= read -r one_act <&3; do
      do_action "$one_act"
      [ "$INTERRUPTED" = 1 ] && break
    done 3< "$TMP/actions"

    if [ "$INTERRUPTED" = 1 ]; then
      printf '\n  %s⏹ interrupted%s\n' "$YEL" "$RST"
      hist_add user "[The user interrupted the task with Ctrl-C. Wait for new instructions.]"
      return
    fi
    [ "$done_flag" = true ] && break
    { printf 'TOOL RESULTS:\n'; cat "$RES"; } > "$TMP/msg"
    hist_add_file user "$TMP/msg"
  done
  t1=$(date +%s)
  printf '\n  %s✔ finished%s %s· %s step(s) · %ss%s\n' "$GRN" "$RST" "$GRY" "$step" "$((t1 - t0))" "$RST"
}

# ───────────────────────── REPL ─────────────────────────
short_pwd() { case "$PWD" in "$HOME"*) printf '~%s' "${PWD#"$HOME"}" ;; *) printf '%s' "$PWD" ;; esac; }

repl_help() {
  printf '\n  %s/help%s        this help\n  %s/clear%s       forget the conversation\n  %s/model%s       switch backend / models (incl. ALL-at-once mode)\n  %s/ask%s         ask before every command (default)\n  %s/auto%s        run commands without asking\n  %s/cd <dir>%s    change working directory\n  %s!<cmd>%s       run a shell command yourself\n  %s/exit%s        quit\n  %sCtrl-C%s       interrupt the running task\n' \
    "$CYN" "$RST" "$CYN" "$RST" "$CYN" "$RST" "$CYN" "$RST" "$CYN" "$RST" "$CYN" "$RST" "$CYN" "$RST" "$CYN" "$RST" "$CYN" "$RST"
}

repl() {
  printf '\n  %stype a task, e.g.%s build a REST API in go with tests  %s· /help for commands%s\n' "$GRY" "$RST" "$GRY" "$RST"
  while :; do
    INTERRUPTED=0
    [ "$ASK" = 1 ] && mode="${YEL}confirm${RST}" || mode="${GRN}auto${RST}"
    printf '\n%s╭─%s %s%s%s  %s· %s %s· %s%s\n' "$ACC" "$RST" "$BOLD" "$(short_pwd)" "$RST" "$GRY" "$mode" "$GRY" "$BACKEND" "$RST"
    printf '%s╰─❯%s ' "$ACC" "$RST"
    IFS= read -r line || { printf '\n'; break; }
    [ "$INTERRUPTED" = 1 ] && continue
    case "$line" in
      "") continue ;;
      /exit|/quit|exit|quit) break ;;
      /help) repl_help ;;
      /clear) hist_init; clear 2>/dev/null; printf '  %s✓ conversation cleared%s\n' "$GRN" "$RST" ;;
      /model|/provider|/setup) setup_wizard ;;
      /ask)  ASK=1; printf '  %s✓ confirm mode ON — I will ask before every command%s\n' "$GRN" "$RST" ;;
      /auto) ASK=0; printf '  %s! auto mode ON — commands run without asking (sudo still asks)%s\n' "$YEL" "$RST" ;;
      "/cd "*) if cd "${line#/cd }" 2>/dev/null; then printf '  %s✓%s %s\n' "$GRN" "$RST" "$PWD"; else warn "no such directory"; fi ;;
      "!"*) sh -c "${line#!}" ;;
      *) agent "$line" ;;
    esac
  done
  printf '\n  %sbye 👋%s\n\n' "$GRY" "$RST"
}

# ───────────────────────── main ─────────────────────────
ensure_deps
TMP=$(mktemp -d 2>/dev/null || mktemp -d -t recede) || die "cannot create temp dir"
load_config
[ "$SETUP_ONLY" = 1 ] && exit 0
HIST="$TMP/history.json"
RES="$TMP/results"; : > "$RES"
banner
scan_env
hist_init

if [ -n "$TASK" ]; then
  agent "$TASK"
else
  repl
fi
