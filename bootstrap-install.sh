#!/usr/bin/env bash
set -euo pipefail

REPO_ARCHIVE_URL="${1:-https://github.com/shivam-verma-philips-1/ai-team/archive/refs/heads/feature/awesome-copilot-adoption-v4.3.tar.gz}"
INSTALL_ROOT="${AI_TEAM_INSTALL_ROOT:-$HOME/.ai-team-src}"

if ! command -v pwsh >/dev/null 2>&1; then
  echo "pwsh is required. Install PowerShell 7 first."
  exit 1
fi

mkdir -p "$INSTALL_ROOT"
ARCHIVE_PATH="$INSTALL_ROOT/ai-team.tar.gz"
EXTRACT_ROOT="$INSTALL_ROOT/extract"
rm -rf "$EXTRACT_ROOT"
mkdir -p "$EXTRACT_ROOT"

if command -v curl >/dev/null 2>&1; then
  curl -fsSL "$REPO_ARCHIVE_URL" -o "$ARCHIVE_PATH"
elif command -v wget >/dev/null 2>&1; then
  wget -qO "$ARCHIVE_PATH" "$REPO_ARCHIVE_URL"
else
  echo "curl or wget is required."
  exit 1
fi

tar -xzf "$ARCHIVE_PATH" -C "$EXTRACT_ROOT"
REPO_DIR="$(find "$EXTRACT_ROOT" -mindepth 1 -maxdepth 1 -type d | head -n 1)"

if [ -z "$REPO_DIR" ] || [ ! -f "$REPO_DIR/install-ai-team-global.sh" ]; then
  echo "Unable to locate extracted ai-team repository content."
  exit 1
fi

"$REPO_DIR/install-ai-team-global.sh"
echo "Bootstrap install complete from: $REPO_ARCHIVE_URL"
