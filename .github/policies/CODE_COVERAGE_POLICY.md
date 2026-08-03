# AI Team CI Coverage Policy

## Required Gates

- Executable test coverage must be >= 90% for PowerShell scripts validated in CI.
- Rule-check coverage must be >= 90% across workflow/prompt/docs contract assertions.

## Scope

- Executable coverage scope:
  - scripts/ci/*.ps1
  - setup-ai-team.ps1
  - install-ai-team-command.ps1
- Rule-check scope:
  - workflow contract checks
  - mocked transcript checks (bug/story/task/refactoring/hotfix)
  - policy/security checks
  - hallucination/token-cost checks

## Enforcement

The GitHub workflow ai-team-ci-verification enforces these thresholds on:

- pull_request events (opened/synchronize/reopened)
- push events to master

Any threshold failure blocks the workflow.