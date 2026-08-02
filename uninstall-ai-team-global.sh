#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="$HOME/.local/bin"
rm -f "$INSTALL_DIR/ai-team" "$INSTALL_DIR/ai-new"

for profile_file in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.profile"; do
  if [ -f "$profile_file" ]; then
    tmp_file="${profile_file}.ai-team.tmp"
    grep -Fv 'export PATH="$HOME/.local/bin:$PATH"' "$profile_file" > "$tmp_file" || true
    mv "$tmp_file" "$profile_file"
  fi
done

case ":$PATH:" in
  *":$HOME/.local/bin:"*)
    PATH="$(printf '%s' "$PATH" | awk -v RS=: -v ORS=: '$0 != ENVIRON["HOME"] "/.local/bin" {print}' | sed 's/:$//')"
    export PATH
    ;;
esac

echo "Removed ai-team global launchers from: $INSTALL_DIR"
echo "Open a new shell to confirm ai-team is no longer on PATH."
