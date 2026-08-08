# Migrating to AI Team 5.2

## Existing projects

Run a read-only preview, then apply a verified update:

```powershell
pwsh -File .\ai-team.ps1 preview -TargetProjectPath C:\path\to\project
pwsh -File .\ai-team.ps1 update -TargetProjectPath C:\path\to\project -Force
pwsh -File .\ai-team.ps1 doctor -TargetProjectPath C:\path\to\project
```

The deployment journal and rollback keep an interrupted refresh recoverable. Project-owned `AGENTS.md` content, MCP files, runtime context/work caches, plan-gate state, architecture, overrides, and runbooks are protected. Do not use `Setup-AITeam -Force` as a substitute for trust verification; it is a compatibility shim that invokes the same verified lifecycle.

## New projects

Use `new` (or `New-AITeamProject`) to create the folder and bootstrap it in one operation. Codex picks up the project automatically through `AGENTS.md`; Copilot uses its adapter and hooks. Ask `test ai-team codex runtime` for a read-only multi-agent smoke test when a live Codex runtime is available.

## Trust and offline operation

Stable installs and updates require a signed release manifest, matching hashes, and attestation. `master` is preview-only. Offline `doctor` is useful for inspecting an already installed package, but an unsigned or unverifiable package must not be applied. If recovery is reported, rerun `status`/`doctor` and follow the journal guidance before retrying.
