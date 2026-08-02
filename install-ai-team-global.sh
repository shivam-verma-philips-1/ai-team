#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAUNCHER_PATH="$SCRIPT_DIR/ai-team-launcher.ps1"

if ! command -v pwsh >/dev/null 2>&1; then
  echo "pwsh is required. Install PowerShell 7 first."
  exit 1
fi

INSTALL_DIR="$HOME/.local/bin"
mkdir -p "$INSTALL_DIR"

cat > "$INSTALL_DIR/ai-team" <<EOF
#!/usr/bin/env bash
set -euo pipefail
pwsh -ExecutionPolicy Bypass -File "$LAUNCHER_PATH" "\$@"
EOF

cat > "$INSTALL_DIR/ai-new" <<EOF
#!/usr/bin/env bash
set -euo pipefail
pwsh -ExecutionPolicy Bypass -File "$LAUNCHER_PATH" "\$@"
EOF

chmod +x "$INSTALL_DIR/ai-team" "$INSTALL_DIR/ai-new"

for profile_file in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.profile"; do
  if [ -f "$profile_file" ] || [ "$(basename "$profile_file")" = ".profile" ]; then
    if [ ! -f "$profile_file" ]; then
      touch "$profile_file"
    fi
    if ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$profile_file"; then
      printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$profile_file"
    fi
  fi
done

case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

echo "Installed ai-team global launchers to: $INSTALL_DIR"
echo "Commands available after opening a new shell: ai-team, ai-new"
echo "Current shell can use them now if PATH refresh succeeded."
echo "Examples:"
echo "  ai-team my-app"
echo "  ai-team existing /path/to/existing-app"
echo "  ai-team refresh"
echo "  ai-team refresh v3"
echo "  ai-team self-update"
echo "  ai-team self-update v3"
