# Runtime Support Matrix

## Purpose

This repository ships one canonical ai-team workflow contract that can be used across multiple GitHub Copilot surfaces, but not every client can execute the same runtime primitives.

## Support Matrix

| Client | Support Level | Runtime Behavior | Required Files |
|---|---|---|---|
| VS Code Copilot Chat | Full | Executes `.github/agents/*.agent.md` subagents, `.github/hooks/*.json` governance hooks, and the hook-backed PLAN GATE state file | `ai-team/WORKFLOW.github-copilot.yaml`, `ai-team/*.prompt.md`, `.github/agents/`, `.github/hooks/`, `ai-team/runtime/plan-gate-state.json`, `ai-team/runtime/scripts/` |
| GitHub CLI (`gh`) | Companion | Does not execute custom agents or hooks; used for branch, PR, review, and CI operations around the same workflow | `ai-team/WORKFLOW.github-copilot.yaml`, `scripts/ci/`, `scripts/automation/` |
| GitHub Copilot on github.com | Fallback | Uses the canonical workflow and prompts as a manual orchestration contract; PLAN GATE is conversational rather than hook-enforced | `ai-team/WORKFLOW.github-copilot.yaml`, `ai-team/*.prompt.md` |

## Operating Plan

### VS Code Copilot Chat

Use `orchestrator` as the entry point. The orchestrator routes planner, coder, reviewer, tester, and advisor subagents through the four-phase backbone. PLAN GATE is enforced by `.github/hooks/plan-gate.json` and `ai-team/runtime/plan-gate-state.json`.

### GitHub CLI

Use GitHub CLI for repository operations around the same contract:

- `gh pr create` / `gh pr view` / `gh pr checks`
- `pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-CiVerification.ps1 -RepoRoot .`
- `pwsh -ExecutionPolicy Bypass -File .\ai-team\runtime\scripts\Set-PlanGateState.ps1 -PlanStatus approved -SecuritySignOff CLEAR -ApprovedBy <name>` for local hook-state testing

GitHub CLI is an operational companion, not a multi-agent runtime.

### GitHub Copilot on github.com

GitHub web Copilot can follow `ai-team/WORKFLOW.github-copilot.yaml`, but it does not currently execute repository-local custom agents or hooks. Use the workflow as a manual contract:

1. Ask for planning first.
2. Wait for the PLAN GATE package.
3. Approve explicitly in the conversation before implementation.
4. Use CI evidence and PR review comments as the reviewer/tester closure signal.

## Reduction Review

- Root-level workflow and prompt files are compatibility mirrors; keep them unless the migration contract changes.
- `artifacts/reports/ci/*.json` files are tracked CI evidence outputs in this repository; keep them unless the CI harness is redesigned.
- Duplicate setup-script parse assertions were removed from `tests/ci/SetupScripts.Tests.ps1` because `tests/ci/HybridRuntime.Tests.ps1` already covers the automation scripts directly.
