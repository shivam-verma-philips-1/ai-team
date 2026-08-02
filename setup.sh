#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: ./setup.sh <target-project-path> [--skip-arch] [--single-folder] [--skip-online]"
  echo "Example: ./setup.sh /c/Projects/my-new-app"
  exit 1
fi

TARGET_PATH="$1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

ARGS=( -ExecutionPolicy Bypass -File "$SCRIPT_DIR/setup-ai-team.ps1" -TargetProjectPath "$TARGET_PATH" -CreateMcpTemplate -Force )

for arg in "${@:2}"; do
  if [ "$arg" = "--skip-arch" ]; then
    ARGS+=( -SkipArchitectureScaffold )
  elif [ "$arg" = "--single-folder" ]; then
    ARGS+=( -SingleFolderMode )
  elif [ "$arg" = "--skip-online" ]; then
    ARGS+=( -SkipOnlineGithubTemplates )
  fi
done

pwsh "${ARGS[@]}"
