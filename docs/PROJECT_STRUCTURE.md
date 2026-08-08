# AI Team Project Structure

This document defines the intended repository layout for readability and scalable evolution.

## Top-Level Modules

- Agent contracts and orchestration:
  - .ai-team/WORKFLOW.yaml (single canonical contract)
  - .ai-team/WORKFLOW.codex.yaml (thin Codex adapter)
  - .ai-team/WORKFLOW.github-copilot.yaml (thin Copilot adapter)
  - .ai-team/*.prompt.md (10 role prompts)
  - .ai-team/skills/<name>/SKILL.md (discoverable skill library; role prompts reference these instead of embedding skill prose)
- Execution-discipline runtime (v5.2):
  - .ai-team/runtime/work/ (git-ignored, per-plan ledgers/briefs/reports/review packages)
  - .ai-team/runtime/scripts/Initialize-PlanWorkspace.ps1, Write-ProgressLedger.ps1, New-TaskBrief.ps1, New-ReviewPackage.ps1
  - .ai-team/runtime/scripts/Invoke-SessionStartHook.ps1 + .github/hooks/session-start.json (best-effort; see using-ai-team skill for the guaranteed fallback)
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

1. Use `.ai-team/` as canonical source for workflow and prompt contracts.
2. CI must validate canonical package presence.
3. Put all CI logic in scripts/ci with one script per concern.
4. Keep test fixtures under tests/fixtures and executable tests under tests/ci.
5. Add any new required CI gate to both:
   - scripts/ci/Invoke-CiVerification.ps1
   - tests/ci/CiHarness.Tests.ps1
6. Keep release and test checklist docs in sync with workflow gating behavior.
7. New skills go under `.ai-team/skills/<name>/SKILL.md` (frontmatter `name` + trigger-only `description`) and must be registered in `.ai-team/WORKFLOW.yaml` `skill_library` before a role prompt references them; validate with `scripts/ci/Assert-SkillLibrary.ps1`.

## Scalability Guidance

- Prefer additive modules over refactoring file paths that are part of runtime contracts.
- Introduce new governance checks as separate scripts to avoid monolithic CI files.
- Use report JSON artifacts for each suite to support observability and future trend dashboards.
