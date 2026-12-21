#!/bin/sh
# Install recede into a bin folder on your PATH. No build step. No root needed.
set -eu

usage() {
  cat <<'EOF'
Install recede.

Usage:
  sh install.sh [--help]

Environment:
  RECEDE_INSTALL_DIR    Where to put the 'recede' command (default: $HOME/.local/bin)
  RECEDE_NO_PATH_UPDATE Set to 1 to skip editing shell profile files

Requirements: sh, curl, jq.
EOF
}

for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    *) printf 'install.sh: unknown option: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SOURCE="$ROOT/recede"
INSTALL_DIR=${RECEDE_INSTALL_DIR:-"$HOME/.local/bin"}
BIN="$INSTALL_DIR/recede"

if [ ! -f "$SOURCE" ]; then
  printf 'install.sh: cannot find %s\n' "$SOURCE" >&2
  exit 1
fi

missing=""
for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    missing="$missing $cmd"
  fi
done
if [ -n "$missing" ]; then
  printf 'install.sh: missing required command(s):%s\n' "$missing" >&2
  printf 'Install them first, for example:\n' >&2
  printf '  Debian/Ubuntu: sudo apt-get install curl jq\n' >&2
  printf '  Fedora:        sudo dnf install curl jq\n' >&2
  printf '  macOS:         brew install curl jq\n' >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR"
TMP="$BIN.tmp.$$"
cp "$SOURCE" "$TMP"
chmod 755 "$TMP"
mv "$TMP" "$BIN"
printf 'Installed recede to %s\n' "$BIN"

# Add the install folder to PATH when needed.
if [ "${RECEDE_NO_PATH_UPDATE:-0}" != "1" ]; then
  case ":${PATH:-}:" in
    *":$INSTALL_DIR:"*)
      ;;
    *)
      START='# >>> recede >>>'
      END='# <<< recede <<<'
      PATH_LINE="export PATH=\"$INSTALL_DIR:\$PATH\""
      UPDATED=0
      for rc in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.zshrc"; do
        [ -f "$rc" ] || continue
        if grep -Fq "$START" "$rc" 2>/dev/null; then
          continue
        fi
        {
          printf '\n%s\n' "$START"
          printf '%s\n' "$PATH_LINE"
          printf '%s\n' "$END"
        } >> "$rc"
        printf 'Added %s to PATH in %s\n' "$INSTALL_DIR" "$rc"
        UPDATED=1
      done
      if [ "$UPDATED" = 0 ]; then
        rc="$HOME/.profile"
        {
          printf '\n%s\n' "$START"
          printf '%s\n' "$PATH_LINE"
          printf '%s\n' "$END"
        } >> "$rc"
        printf 'Added %s to PATH in %s\n' "$INSTALL_DIR" "$rc"
      fi
      ;;
  esac
fi

printf '\nNext steps:\n'
case ":${PATH:-}:" in
  *":$INSTALL_DIR:"*) ;;
  *) printf '  1. Open a new terminal, or run: export PATH="%s:$PATH"\n' "$INSTALL_DIR" ;;
esac
printf '  Run: recede\n'
printf '  Check setup: recede --doctor\n'
printf '  See providers: recede --list-providers\n\n'
printf 'To uninstall later: sh "%s/uninstall.sh"\n' "$ROOT"
