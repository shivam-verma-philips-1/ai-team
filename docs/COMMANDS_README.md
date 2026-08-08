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

- install the canonical `ai-team/WORKFLOW.yaml` and thin Codex/Copilot adapters
- create or refresh the setup-managed AI Team block in project-root `AGENTS.md` without replacing user-authored instructions

- copy the ai-team package into the target project
- create or update `.github/copilot-instructions.md`
- create `ai-team/runtime/context/README.md`
- create `ai-team/runtime/context/ai-team-context-manifest.md`
- create the scalable workspace scaffold by default
- generate `ai-team/bootstrap-next-steps.md`

## Create a New Empty Project Folder + Bootstrap

Use this when the project folder does not exist yet and you want ai-team support in one command:

```powershell
New-AITeamProject -ParentPath "C:\path\to\workspace" -ProjectName "my-new-project" -CreateMcpTemplate -Force
```

This command:

- creates the new folder if missing
- validates non-empty folder safety (requires `-Force` to proceed)
- runs `Setup-AITeam` against that new folder

## Refresh an Existing Project

If the project is already set up, rerun the same command with `-Force` to refresh the bootstrap content after ai-team changes:

```powershell
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force
```

If you want to keep the project lighter, skip the architecture scaffold:

```powershell
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force -SkipArchitectureScaffold
```

## Verify Codex or Copilot Is Using ai-team

In Codex or VS Code Copilot chat, run:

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

## Lifecycle commands and exit codes

The public entry point is `ai-team.ps1` (or the installed `Setup-AITeam` shim):

| Command | Purpose |
|---|---|
| `new` | Create and bootstrap a project directory |
| `install` | Install a verified package into an existing project |
| `status` | Report installed version and manifest drift |
| `update` | Preview/apply a verified stable update |
| `preview` | Read-only plan for install/update, including `master` |
| `doctor` | Verify manifests, hashes, and runtime wiring |
| `self-update` | Stage a verified CLI/package update transactionally |

Success returns `0`; fatal or usage/validation errors return `1`; warnings, previews, or available updates return `2`; conflicts, trust, integrity, or policy failures return `3`. There is no separate transactional/recovery exit code. Use `preview` and then `doctor` in offline environments. Protected project files are never replaced by package refresh.

```text
show ai-team context
```

## Refresh Context After Repository Changes

Use these chat triggers after setup when the project or ai-team changes:

- `refresh ai-team context` — rebuild all project context files
- `refresh security context` — rebuild security context only
- `show ai-team context` — list current context files and timestamps

## Run Repository CI Verification Locally

Use this before opening a PR to mirror required GitHub workflow checks:

```powershell
pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-CiVerification.ps1 -RepoRoot .
```

Run executable tests (Pester):

```powershell
pwsh -ExecutionPolicy Bypass -Command "Invoke-Pester -Path .\tests\ci -Output Detailed"
```

Generate an improvement report using ai-team self-review rules:

```powershell
pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-AITeamSelfReview.ps1 -RepoRoot .
```

Optional model-assisted review (Claude/GPT). Set one of these env vars first:

- `OPENAI_API_KEY`
- `ANTHROPIC_API_KEY`

Then run:

```powershell
pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-OptionalModelReview.ps1 -RepoRoot .
```

## Run the Feature-Dev Planning Cycle

Claude's plugin uses `/feature-dev`, but in GitHub Copilot chat you should trigger the same behavior with natural language:

```text
feature-dev: Add role-based access control to the admin portal
```

or

```text
Run the feature-dev planning cycle for checkout retry handling
```

Expected behavior:

- Tech Lead refines the feature request
- the team explores similar code paths first
- clarifying questions are asked before architecture design
- architecture options are compared before implementation
- ai-team still stops at `⏸ PLAN GATE` until you approve

## Recommended Project Context Layout

The project-local context lives under:

```text
ai-team/runtime/context/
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

## GitHub Online Copilot Agent Compatibility

`ai-team` fully supports Codex through project-root `AGENTS.md` and `ai-team/WORKFLOW.codex.yaml`, and GitHub Copilot in VS Code through `.github/copilot-instructions.md` and `ai-team/WORKFLOW.github-copilot.yaml`. Both adapters load the same `ai-team/WORKFLOW.yaml` contract.

For GitHub's online Copilot coding agent (cloud/PR agent):

- Supported: repository files, prompts, and instruction files committed to the repository.
- Not supported: local VS Code chat triggers and local runtime tooling assumptions (for example local profile commands or local MCP state).

Recommendation:

- Keep ai-team orchestration files committed in the target repository.
- Use CI checks and repository-level instructions for cloud agent workflows.
- Treat `test ai-team workflow` as a Codex or VS Code validation path.
