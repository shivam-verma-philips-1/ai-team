# AI Team Online GitHub Copilot Mode

This guide defines how to run ai-team from GitHub web and mobile with branch + pull request delivery.

## Scope

Online mode is for issue/PR-driven implementation where GitHub Copilot coding agent is assigned from GitHub.

## Entry Flow

1. Create an issue using one of the ai-team templates:
  - `[START] AI Team Online Quickstart`
   - `[BUG] AI Team Online Task`
   - `[TASK] AI Team Online Task`
   - `[STORY] AI Team Online Task`
2. Fill objective, acceptance criteria, and constraints.
3. Assign the issue to GitHub Copilot coding agent.
4. Agent creates a branch and opens a PR.
5. Team reviews PR evidence and approves merge after all required checks pass.

## Required Governance Contract

- Always create a branch + PR for implementation.
- Never push directly to protected branches.
- PR must include:
  - objective
  - work type
  - plan summary
  - file-level change map
  - risks and mitigations
  - verification evidence
- Human reviewer approval is required before merge.

## Required Checks

- Unit/integration tests
- Lint/format checks
- Security checks
- PR template compliance checks

Recommended required status checks:

- `ai-team-pr-governance / enforce-template`
- `ai-team-pr-governance / human-approval`
- `ai-team-ci-gates / quality-gates`
- `ai-team-security-scan / CodeQL`

## Mobile App Usage

GitHub mobile app is supported for:
- creating and updating issues
- adding clarification comments
- reviewing PR conversation and status checks

GitHub mobile app is not the preferred path for:
- deep workflow diagnostics
- local context refresh triggers
- local tool execution

For those cases, use VS Code mode.

## VS Code vs Online Mode

Use VS Code mode when you need:
- `test ai-team workflow`
- `refresh ai-team context`
- `show ai-team context`
- local MCP/runtime dependent operations

Use online mode when you need:
- issue-assignment-driven branch + PR implementation
- lightweight mobile/web collaboration

## Bootstrap Recommendation

For repositories that primarily operate from GitHub web/mobile, bootstrap using:

`ai-team existing <project-path> --online-first`

This profile enables:
- single-folder ai-team layout
- online GitHub scaffolding
- reduced local-only scaffolding for cleaner online-first operation
