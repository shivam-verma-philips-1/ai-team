#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: ./setup.sh <target-project-path> [--skip-arch]"
  echo "Example: ./setup.sh /c/Projects/my-new-app"
  exit 1
fi

TARGET_PATH="$1"
SKIP_ARCH="${2:-}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

ARGS=( -ExecutionPolicy Bypass -File "$SCRIPT_DIR/setup-ai-team.ps1" -TargetProjectPath "$TARGET_PATH" -CreateMcpTemplate -Force )

if [ "$SKIP_ARCH" = "--skip-arch" ]; then
  ARGS+=( -SkipArchitectureScaffold )
fi

pwsh "${ARGS[@]}"
