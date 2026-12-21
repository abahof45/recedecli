#!/bin/sh
# Remove the recede command. Saved keys are kept unless you pass --purge.
set -eu

usage() {
  cat <<'EOF'
Uninstall recede.

Usage:
  sh uninstall.sh [--purge] [--help]

Options:
  --purge     Also delete the saved config folder, including saved API keys.

Environment:
  RECEDE_INSTALL_DIR    Folder where recede was installed (default: $HOME/.local/bin)
  RECEDE_CONFIG_DIR     Config folder (default: ${XDG_CONFIG_HOME:-$HOME/.config}/recede)
EOF
}

PURGE=0
for arg in "$@"; do
  case "$arg" in
    --purge) PURGE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'uninstall.sh: unknown option: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

INSTALL_DIR=${RECEDE_INSTALL_DIR:-"$HOME/.local/bin"}
BIN="$INSTALL_DIR/recede"
if [ -n "${RECEDE_CONFIG_DIR:-}" ]; then
  CONFIG_DIR=$RECEDE_CONFIG_DIR
else
  CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/recede"
fi

if [ -e "$BIN" ] || [ -L "$BIN" ]; then
  rm -f "$BIN"
  printf 'Removed %s\n' "$BIN"
else
  printf 'recede was not installed at %s\n' "$BIN"
fi

# Remove the PATH block that install.sh added.
for rc in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.zshrc"; do
  [ -f "$rc" ] || continue
  if grep -Fq '# >>> recede >>>' "$rc" 2>/dev/null; then
    TMP="$rc.recede.$$"
    awk '
      $0 == "# >>> recede >>>" { skip=1; next }
      $0 == "# <<< recede <<<" { skip=0; next }
      !skip { print }
    ' "$rc" > "$TMP"
    mv "$TMP" "$rc"
    printf 'Removed the recede PATH entry from %s\n' "$rc"
  fi
done

if [ "$PURGE" = 1 ]; then
  if [ -d "$CONFIG_DIR" ]; then
    rm -rf "$CONFIG_DIR"
    printf 'Removed config folder %s\n' "$CONFIG_DIR"
  else
    printf 'No config folder at %s\n' "$CONFIG_DIR"
  fi
else
  printf 'Kept config folder %s (use --purge to remove saved keys)\n' "$CONFIG_DIR"
fi

printf 'Done.\n'
