#!/bin/sh
# recede uninstaller — removes the binary, PATH entries and (optionally) your saved config
#   ./uninstall.sh            interactive
#   ./uninstall.sh --yes      remove everything, no questions
#   ./uninstall.sh --keep-config

YES=0; KEEP=0
for a in "$@"; do
  case "$a" in
    -y|--yes) YES=1 ;;
    --keep-config) KEEP=1 ;;
    -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
  esac
done

if [ -t 1 ] && [ -z "$NO_COLOR" ]; then
  E=$(printf '\033'); R="$E[0m"; G="$E[38;5;78m"; Y="$E[38;5;221m"; P="$E[38;5;141m"; D="$E[2m"; X="$E[38;5;203m"; FANCY=1
else
  R=""; G=""; Y=""; P=""; D=""; X=""; FANCY=0
fi
nap() { [ "$FANCY" = 1 ] && sleep "$1"; return 0; }

bar() {
  printf '  %s%s%s ' "$D" "$1" "$R"
  i=0
  while [ $i -lt 20 ]; do printf '%s▰%s' "$P" "$R"; i=$((i + 1)); nap 0.02; done
  printf ' %s✓%s\n' "$G" "$R"
}

printf '\n  %s◆ recede uninstaller%s\n\n' "$P" "$R"

CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/recede"
FOUND=0

for f in "$HOME/.local/bin/recede" "/usr/local/bin/recede" "/usr/bin/recede" "$(command -v recede 2>/dev/null)"; do
  [ -n "$f" ] || continue
  [ -e "$f" ] || [ -L "$f" ] || continue
  FOUND=1
  if [ $YES = 0 ]; then
    printf '  remove %s ? [Y/n] ' "$f"; read -r a
    case "$a" in n|N) continue ;; esac
  fi
  if rm -f "$f" 2>/dev/null; then :
  elif command -v sudo >/dev/null 2>&1; then sudo rm -f "$f"
  fi
  if [ -e "$f" ] || [ -L "$f" ]; then printf '  %s✗ could not remove %s%s\n' "$X" "$f" "$R"; else bar "removing $f"; fi
done

[ $FOUND = 0 ] && printf '  %snothing to remove — recede is not installed.%s\n' "$Y" "$R"

# PATH blocks added by install.sh
for rc in "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.profile" "$HOME/.config/fish/config.fish"; do
  if [ -f "$rc" ] && grep -q '# >>> recede >>>' "$rc" 2>/dev/null; then
    sed -i.recede.bak '/# >>> recede >>>/,/# <<< recede <<</d' "$rc" && rm -f "$rc.recede.bak"
    bar "cleaning PATH entry in $rc"
  fi
done

if [ -d "$CONF_DIR" ] && [ $KEEP = 0 ]; then
  ans=y
  if [ $YES = 0 ]; then printf '  also delete saved API keys & config (%s) ? [y/N] ' "$CONF_DIR"; read -r ans; fi
  case "$ans" in y|Y) rm -rf "$CONF_DIR"; bar "deleting config" ;; *) printf '  %skept %s%s\n' "$D" "$CONF_DIR" "$R" ;; esac
fi

printf '\n  %sall clean. thanks for trying recede 👋%s\n\n' "$G" "$R"
