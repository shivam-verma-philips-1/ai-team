# AI Team Commands README

This document is the operator reference for setting up, refreshing, and verifying ai-team in any project.

## Install the Global Command

Run this once from the ai-team repository root:

```powershell
pwsh -ExecutionPolicy Bypass -File .\install-ai-team-command.ps1
. $PROFILE.CurrentUserAllHosts
```

After that, `Setup-AITeam` is available in any PowerShell session that loads your profile.

## Install the Real Global CLI

Use this when you want `ai-team` available like a normal system command from any directory.

### Windows

```powershell
pwsh -ExecutionPolicy Bypass -File .\install-ai-team-global.ps1
```

### macOS / Linux

```bash
chmod +x ./install-ai-team-global.sh
./install-ai-team-global.sh
```

After installation, use:

```text
ai-team my-new-project
ai-team existing /path/to/existing-project
ai-team existing /path/to/existing-project --single-folder
ai-team existing /path/to/existing-project --single-folder --skip-online
ai-team existing /path/to/existing-project --online-first
ai-team existing /path/to/existing-project --parallel-ready
ai-team refresh
ai-team refresh v3
ai-team self-update
ai-team self-update v3
```

From Windows CMD in the repository root (without global install), use:

```cmd
ai-team.cmd refresh
ai-team.cmd self-update
```

Command behavior:

- `ai-team my-new-project` creates a new folder in the current directory and bootstraps it.
- `ai-team new my-new-project --parent /path/to/workspace` creates a new project folder in a specific parent path.
- `ai-team existing /path/to/existing-project` bootstraps an already existing project folder.

### One-Line Install From GitHub

Windows:

```powershell
irm https://raw.githubusercontent.com/shivam-verma-philips-1/ai-team/main/bootstrap-install.ps1 | iex
```

macOS / Linux:

```bash
curl -fsSL https://raw.githubusercontent.com/shivam-verma-philips-1/ai-team/main/bootstrap-install.sh | bash
```

## Uninstall the Global CLI

Windows:

```powershell
pwsh -ExecutionPolicy Bypass -File .\uninstall-ai-team-global.ps1
```

macOS / Linux:

```bash
./uninstall-ai-team-global.sh
```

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
- create online GitHub scaffolding by default (`.github/ISSUE_TEMPLATE`, `.github/pull_request_template.md`, `.github/workflows/ai-team-pr-governance.yml`, `.github/workflows/ai-team-ci-gates.yml`, `.github/workflows/ai-team-security-scan.yml`, `.github/ONLINE_BRANCH_PROTECTION.md`)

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

Global CLI refresh (recommended for auto-download from GitHub):

```text
ai-team refresh
ai-team refresh v3
ai-team refresh --project C:\path\to\your-project
ai-team refresh --project C:\path\to\your-project --ref main
```

Notes:

- `ai-team refresh` defaults to the current folder as target project.
- It tries GitHub archive sources in this order: explicit `--repo-archive-url`, `AI_TEAM_REPO_ARCHIVE_URL`, requested ref, then `main`.
- Use `--no-force` if you need non-destructive refresh semantics.
- Add `--single-folder` to keep generated assets contained under `ai-team/`.
- Add `--skip-online` to skip creating online GitHub issue/PR/governance scaffold files.
- Add `--online-first` for web/mobile-first repositories (single-folder + skip-arch + no-mcp profile).
- Add `--parallel-ready` for web/mobile-first repositories that need parallel fanout scaffolding (online-first + parent template + fanout workflow).

Global CLI self-update (updates launcher + refreshes project):

```text
ai-team self-update
ai-team self-update v3
ai-team self-update --project C:\path\to\your-project
```

Notes:

- `ai-team self-update` updates the global launchers in the user bin folder and then reapplies setup.
- If archive download fails but the current source is a git clone, it falls back to `git pull --ff-only`.
- Add `--single-folder` to keep generated assets contained under `ai-team/`.
- Add `--skip-online` to skip creating online GitHub issue/PR/governance scaffold files.
- Add `--online-first` for web/mobile-first repositories (single-folder + skip-arch + no-mcp profile).
- Add `--parallel-ready` to retain and refresh parallel fanout scaffolding during self-update.

## Parallel Fanout (Online)

When bootstrapped with `--parallel-ready`, ai-team adds:

- `.github/ISSUE_TEMPLATE/ai-team-parallel-parent.yml`
- `.github/workflows/ai-team-parallel-fanout.yml`

Execution flow:

1. Create a parent issue with the parallel parent template.
2. Add independent workstreams (`Title | Description`, one per line).
3. Trigger fanout by adding label `parallel-fanout` to the parent issue, or run workflow dispatch manually.
4. Assign generated child issues to Copilot coding agent for concurrent branch/PR work.
5. Merge child PRs after required checks and human approvals.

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

## GitHub Online Copilot Agent Compatibility

`ai-team` fully supports GitHub Copilot in VS Code through `.github/copilot-instructions.md` and workspace-local files.

For GitHub's online Copilot coding agent (cloud/PR agent):

- Supported: repository files, prompts, and instruction files committed to the repository.
- Not supported: local VS Code chat triggers and local runtime tooling assumptions (for example local profile commands or local MCP state).

Recommendation:

- Keep ai-team orchestration files committed in the target repository.
- Use CI checks and repository-level instructions for cloud agent workflows.
- Treat `test ai-team workflow` and other chat triggers as VS Code-first validation paths.

Online operations detail: [docs/ONLINE_GITHUB_COPILOT_MODE.md](docs/ONLINE_GITHUB_COPILOT_MODE.md)
Project folder architecture detail: [docs/PROJECT_FOLDER_ARCHITECTURE.md](docs/PROJECT_FOLDER_ARCHITECTURE.md)
