# AI Team Project Folder Architecture

This document defines the recommended project folder architecture after ai-team bootstrap.

## Goals

- Keep application source code separate from ai-team orchestration assets.
- Support GitHub web/mobile issue-to-PR workflows.
- Preserve VS Code deep-mode capabilities when needed.

## Recommended Layout (Online-First)

```text
<project-root>/
  .github/
    copilot-instructions.md
    pull_request_template.md
    ONLINE_BRANCH_PROTECTION.md
    ISSUE_TEMPLATE/
      ai-team-online-quickstart.yml
      ai-team-parallel-parent.yml
      ai-team-bug.yml
      ai-team-task.yml
      ai-team-story.yml
      config.yml
    workflows/
      ai-team-pr-governance.yml
      ai-team-ci-gates.yml
      ai-team-security-scan.yml
      ai-team-parallel-fanout.yml
  .vscode/
    mcp.json
  ai-team/
    prompts/
      *.prompt.md
    WORKFLOW.github-copilot.yaml
    README.md
    docs/
      ONLINE_GITHUB_COPILOT_MODE.md
      architecture/
      runbooks/
    .ai-team/
      policies/
      overrides/
      templates/
    artifacts/
      context/
      reports/
      telemetry/
    scripts/
      automation/
```

## Separation Rules

1. Application code stays in application-owned folders (for example `src/`, `app/`, `backend/`, `frontend/`).
2. AI-team execution assets stay under `ai-team/` and `.github/` only.
3. Never place ai-team generated context directly in application source folders.
4. Online governance lives in `.github/workflows` and templates.

## Mode Profiles

- `--online-first`: best for GitHub web/mobile-driven delivery.
- `--single-folder`: best for clean root separation while keeping local tooling.
- `--skip-online`: for local-only experimentation without `.github` scaffolding.

## Upgrade and Maintenance

1. Run `ai-team refresh --single-folder` for standard upgrades.
2. Run `ai-team self-update --online-first` for online-first repos.
3. Keep branch protection checks aligned with `.github/ONLINE_BRANCH_PROTECTION.md`.
