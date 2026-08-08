---
name: writing-plans
description: Use when you have an approved design or requirements for a multi-step task, before touching code — produces the PLAN GATE-ready implementation plan.
---

# Writing Plans

## Overview

Write an implementation plan assuming the implementer has zero context for this codebase. Every task states exactly which files to touch, the interfaces it produces and consumes, and how to verify it. DRY, YAGNI, TDD, frequent small commits.

## Scope Check

If the approved design spans multiple independent subsystems, it should already have been split during `.ai-team/skills/brainstorming/SKILL.md`. If it wasn't, split the plan now — one plan per subsystem, each producing working, independently testable software.

## Plan Header (required)

Every plan must open with:

```markdown
# [Feature Name] Implementation Plan

**Goal:** [one sentence]
**Architecture:** [2-3 sentences]
**Tech Stack:** [key technologies/libraries]

## Global Constraints
[Project-wide requirements that apply to every task below: version floors,
naming rules, platform requirements — exact values, one line each.]
```

Every task's requirements implicitly include the Global Constraints section — a reviewer checks against it even if a task doesn't restate it.

## Task Right-Sizing

A task is the smallest unit that carries its own test cycle and deserves a fresh reviewer's gate. Fold setup/config/docs into the task whose deliverable needs them. Split only where a reviewer could plausibly reject one task while approving its neighbor. Each task ends with an independently testable deliverable, in steps of 2-5 minutes each (write test → verify it fails → implement → verify it passes → commit).

## Task Structure (required per task)

```markdown
### Task N: [Component Name]

**Files:**
- Create: `exact/path/to/file.ext`
- Modify: `exact/path/to/existing.ext:123-145`
- Test: `tests/exact/path/to/test.ext`

**Interfaces:**
- Consumes: [exact signatures this task uses from earlier tasks]
- Produces: [exact function/type names later tasks rely on — the
  implementer of task N+1 sees only their own task, so this is how
  they learn what task N exposes]

- [ ] Step 1: Write the failing test (actual test code inline)
- [ ] Step 2: Run it, verify it fails for the right reason
- [ ] Step 3: Write the minimal implementation (actual code inline)
- [ ] Step 4: Run it, verify it passes
- [ ] Step 5: Commit
```

## No Placeholders

These are plan failures, never acceptable: "TBD", "implement later", "add appropriate error handling" (without showing the handling), "write tests for the above" (without the actual test code), "similar to Task N" (repeat the code instead — tasks may be read out of order), any reference to a type/function not defined in any task.

## Self-Review (before presenting the plan)

1. **Spec coverage** — every requirement in the approved design maps to a task. List gaps.
2. **Placeholder scan** — search for the red-flag patterns above and fix inline.
3. **Type consistency** — do names/signatures used in later tasks match what earlier tasks defined? (`clearLayers()` in Task 3 vs `clearFullLayers()` in Task 7 is a bug.)

Fix issues inline; no need to re-run the whole review after a fix.

## PLAN GATE Mapping

This plan's tasks feed directly into the ai-team `deliverable_contract` sections (`plan`, `file_level_change_map`, `verification_checklist`) presented at the PLAN GATE. The Global Constraints block satisfies `risks_and_mitigations` cross-checks; per-task Interfaces satisfy the ordered-task-list requirement in the Story flow.

## ai-team Integration

- Owned by `tech_lead` and `senior_architect`.
- Hands off to `.ai-team/skills/subagent-driven-development/SKILL.md` after PLAN GATE approval — never before.
