# Runtime Support Matrix

## Purpose

This repository ships one platform-neutral AI Team contract in `.ai-team/WORKFLOW.yaml`. Thin Codex and GitHub Copilot adapters bind that contract to each client's runtime primitives without duplicating flows or policy.

## Support Matrix

| Client | Support Level | Runtime Behavior | Required Files |
|---|---|---|---|
| Codex app, CLI, or IDE | Full | Discovers project `AGENTS.md`, automatically routes engineering prompts, and delegates applicable analysis to Codex subagents | `AGENTS.md`, `.ai-team/WORKFLOW.codex.yaml`, `.ai-team/WORKFLOW.yaml`, `.ai-team/*.prompt.md`, `.ai-team/skills/`, `.ai-team/runtime/` |
| VS Code Copilot Chat | Full | Executes `.github/agents/*.agent.md` subagents and `.github/hooks/*.json` governance hooks through the Copilot adapter | `.ai-team/WORKFLOW.github-copilot.yaml`, `.ai-team/WORKFLOW.yaml`, `.ai-team/*.prompt.md`, `.ai-team/skills/`, `.github/agents/`, `.github/hooks/`, `.ai-team/runtime/` |
| GitHub CLI (`gh`) | Companion | Does not execute custom agents or hooks; used for branch, PR, review, and CI operations around the same canonical workflow | `.ai-team/WORKFLOW.yaml`, `scripts/ci/` |
| GitHub Copilot on github.com | Fallback | Uses the Copilot adapter, canonical workflow, and prompts as a manual contract; PLAN GATE is conversational | `.ai-team/WORKFLOW.github-copilot.yaml`, `.ai-team/WORKFLOW.yaml`, `.ai-team/*.prompt.md` |

## Session-Start Bootstrap (v5.2)

`.github/hooks/session-start.json` and `.ai-team/runtime/scripts/Invoke-SessionStartHook.ps1` are **best-effort**: the `SessionStart` hook event is unverified across the Codex and VS Code Copilot harnesses as of this version. The authoritative activation path is the "Session Bootstrap" section in `AGENTS.md` (and `copilot-instructions.md` in scaffolded target projects), which references `.ai-team/skills/using-ai-team/SKILL.md` directly. If a harness does dispatch `SessionStart`, the hook is a no-op reinforcement of the same bootstrap; if it doesn't, nothing is lost.

## Operating Plan

### Codex

`Setup-AITeam` installs a managed block in project-root `AGENTS.md`. Codex reads that durable project guidance when a task starts, recognizes engineering requests without a special trigger phrase, loads `WORKFLOW.codex.yaml` and the canonical workflow, delegates independent analysis, and stops at PLAN GATE. Non-engineering and explanation-only prompts remain on the normal chat path.

### VS Code Copilot Chat

Use `orchestrator` as the entry point. The Copilot adapter maps the canonical roles to workspace custom agents. PLAN GATE is enforced by `.github/hooks/plan-gate.json` and `.ai-team/runtime/plan-gate-state.json`.

### GitHub CLI

Use GitHub CLI for repository operations around the same contract:

- `gh pr create` / `gh pr view` / `gh pr checks`
- `pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-CiVerification.ps1 -RepoRoot .`
- `pwsh -ExecutionPolicy Bypass -File .\.ai-team\runtime\scripts\Set-PlanGateState.ps1 -PlanStatus approved -SecuritySignOff CLEAR -ApprovedBy <name>` for local hook-state testing

GitHub CLI is an operational companion, not a multi-agent runtime.

### GitHub Copilot on github.com

GitHub web Copilot can load `.ai-team/WORKFLOW.github-copilot.yaml` and then follow `.ai-team/WORKFLOW.yaml`, but it does not currently execute repository-local custom agents or hooks. Use the workflow as a manual contract:

1. Ask for planning first.
2. Wait for the PLAN GATE package.
3. Approve explicitly in the conversation before implementation.
4. Use CI evidence and PR review comments as the reviewer/tester closure signal.

## Reduction Review

- `artifacts/reports/ci/*.json` files are tracked CI evidence outputs in this repository; keep them unless the CI harness is redesigned.
- Duplicate setup-script parse assertions were removed from `tests/ci/SetupScripts.Tests.ps1` because `tests/ci/HybridRuntime.Tests.ps1` already covers the automation scripts directly.
