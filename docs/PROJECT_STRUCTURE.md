# AI Team Project Structure

This document defines the intended repository layout for readability and scalable evolution.

## Top-Level Modules

- Agent contracts and orchestration:
  - WORKFLOW.github-copilot.yaml
  - *.prompt.md (10 role prompts)
- Governance and automation:
  - .github/workflows/
  - .github/policies/
- Reference docs:
  - docs/
- Verification implementation:
  - scripts/ci/
  - tests/ci/
  - tests/fixtures/transcripts/

## Structure Rules

1. Keep agent role prompts at repository root to preserve current packaging and workflow path assumptions.
2. Put all CI logic in scripts/ci with one script per concern.
3. Keep test fixtures under tests/fixtures and executable tests under tests/ci.
4. Add any new required CI gate to both:
   - scripts/ci/Invoke-CiVerification.ps1
   - tests/ci/CiHarness.Tests.ps1
5. Keep release and test checklist docs in sync with workflow gating behavior.

## Scalability Guidance

- Prefer additive modules over refactoring file paths that are part of runtime contracts.
- Introduce new governance checks as separate scripts to avoid monolithic CI files.
- Use report JSON artifacts for each suite to support observability and future trend dashboards.
