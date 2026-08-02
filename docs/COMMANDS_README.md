# AI Team Commands README

This document is the operator reference for setting up, refreshing, and verifying ai-team in any project.

## Install the Global Command

Run this once from the ai-team repository root:

```powershell
pwsh -ExecutionPolicy Bypass -File .\install-ai-team-command.ps1
. $PROFILE.CurrentUserAllHosts
```

After that, `Setup-AITeam` is available in any PowerShell session that loads your profile.

## Bootstrap a Project

```powershell
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force
```

This will:

- copy the ai-team package into the target project
- create or update `.github/copilot-instructions.md`
- create `artifacts/context/README.md`
- create `artifacts/context/ai-team-context-manifest.md`
- create the scalable workspace scaffold by default
- generate `ai-team-bootstrap-next-steps.md`

## Refresh an Existing Project

If the project is already set up, rerun the same command with `-Force` to refresh the bootstrap content after ai-team changes:

```powershell
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force
```

If you want to keep the project lighter, skip the architecture scaffold:

```powershell
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force -SkipArchitectureScaffold
```

## Verify Copilot Is Using ai-team

In VS Code Copilot chat, run:

```text
test ai-team workflow
```

Expected indicators:

- `[SELF-TEST MODE]` banner
- `[CONTEXT-INIT: ...]` or `[CONTEXT: loaded ...]` banner
- participation headers from the required agents
- `⏸ PLAN GATE` before any implementation
- `Overall Health: PASS`

To inspect the stored project-local context, run:

```text
show ai-team context
```

## Refresh Context After Repository Changes

Use these chat triggers after setup when the project or ai-team changes:

- `refresh ai-team context` — rebuild all project context files
- `refresh security context` — rebuild security context only
- `show ai-team context` — list current context files and timestamps

## Recommended Project Context Layout

The project-local context lives under:

```text
artifacts/context/
  README.md
  ai-team-context-manifest.md
  {project}/
    meta.yaml
    base/
    architect/
    engineer/
    qa/
    dev/
    security/
```

This layout keeps generated context inside the project folder and makes refresh behavior auditable.