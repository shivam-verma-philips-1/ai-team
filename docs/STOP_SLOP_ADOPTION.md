# Stop Slop Adoption

## Status

ai-team currently integrates `stop-slop` as a workflow- and prompt-level skill contract.

This is true on both:

- the current `feature/hybrid-4phase-subagents` branch
- `origin/master`

## What Is Integrated

The repository currently includes these `stop-slop` adoption points:

- `ai-team/WORKFLOW.github-copilot.yaml`
  - `stop-slop` is listed under `must_have`
  - `stop-slop` has an activation trigger
  - required signals are `slop_pattern_detection` and `copy_quality_score`
- `ai-team/SENIOR_UI_UX_ENGINEER.prompt.md`
  - contains the slop-pattern audit checklist
  - contains the readability scorecard
- `ai-team/SENIOR_QA_ARCHITECT.prompt.md`
  - verifies the UI/UX output against the same two required signals
- `docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md`
  - maps the skill into the adoption matrix and prompt ownership

## What Is Not Vendored

Neither this branch nor `origin/master` currently vendors the upstream repository structure from `hardikpandya/stop-slop`:

- `SKILL.md`
- `references/phrases.md`
- `references/structures.md`
- `references/examples.md`

That means ai-team currently uses a distilled integration of the skill behavior rather than a local copy of the upstream package.

## Why This Matters

The current approach is enough to route and verify copy-quality behavior inside ai-team, but it is not the same as shipping the upstream skill package intact.

If full vendoring is desired later, it should be handled as a separate change with:

1. explicit source-sync rules
2. a clear update owner
3. tests for local packaged skill files
4. a review of how that package is consumed across VS Code, GitHub CLI, and GitHub Copilot on github.com

## Verification

Current verification should confirm:

- workflow activation routing still contains `stop-slop`
- UI/UX prompt still emits `slop_pattern_detection`
- QA prompt still enforces `copy_quality_score`
- adoption docs still reference the skill

The regression suite for this lives in `tests/ci/StopSlopIntegration.Tests.ps1`.
