#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: ./setup.sh <target-project-path> [--online-first] [--skip-arch] [--single-folder] [--skip-online]"
  echo "Example: ./setup.sh /c/Projects/my-new-app"
  exit 1
fi

TARGET_PATH="$1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

ARGS=( -ExecutionPolicy Bypass -File "$SCRIPT_DIR/setup-ai-team.ps1" -TargetProjectPath "$TARGET_PATH" -CreateMcpTemplate -Force )
ONLINE_FIRST="false"

for arg in "${@:2}"; do
  if [ "$arg" = "--online-first" ]; then
    ONLINE_FIRST="true"
    ARGS+=( -SingleFolderMode -SkipArchitectureScaffold )
  elif [ "$arg" = "--skip-arch" ]; then
    ARGS+=( -SkipArchitectureScaffold )
  elif [ "$arg" = "--single-folder" ]; then
    ARGS+=( -SingleFolderMode )
  elif [ "$arg" = "--skip-online" ]; then
    ARGS+=( -SkipOnlineGithubTemplates )
  fi
done

if [ "$ONLINE_FIRST" = "true" ]; then
  FILTERED_ARGS=()
  for arg in "${ARGS[@]}"; do
    if [ "$arg" != "-CreateMcpTemplate" ]; then
      FILTERED_ARGS+=("$arg")
    fi
  done
  ARGS=("${FILTERED_ARGS[@]}")
fi

pwsh "${ARGS[@]}"
