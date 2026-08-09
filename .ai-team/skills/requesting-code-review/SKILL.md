---
name: requesting-code-review
description: Use when completing an implementation task, finishing a major feature, or before merging — dispatch a reviewer with a self-contained package rather than reviewing inline.
---

# Requesting Code Review

## Overview

**Core principle:** review early, review often, and hand the reviewer a self-contained package — never your own session history.

## When to Request

**Mandatory:** after each task in a subagent-driven implementation loop, after completing a major feature, before merge to the main branch.

**Valuable:** when stuck, before a refactor (as a baseline check), after fixing a complex bug.

## The Review Package

Build a package containing, as a file (not pasted context):
- **Description** — one line on what was built.
- **Requirements reference** — the plan/task section it implements.
- **BASE/HEAD SHAs** (or equivalent diff range) — never `HEAD~1` for multi-commit tasks, since it silently drops all but the last commit.
- **Full diff with context**, plus `git log --oneline` and `git diff --stat` summaries.

Use `.ai-team/runtime/scripts/New-ReviewPackage.ps1 PLAN_FILE BASE HEAD -TaskNumber N -RequirementsReference "<requirements or acceptance criteria>"` to generate this file and pass the printed path to the reviewer. The package includes the selected plan task excerpt, description, requirements reference, commit log, diff stat, and full diff.

## Severity Taxonomy

| Severity | Meaning | Action |
|---|---|---|
| Critical | Blocks progress — correctness, security, or spec violation | Must fix before proceeding |
| Important | Should fix before the task is considered done | Fix before moving to the next task |
| Minor | Worth noting, doesn't block | Record in the progress ledger as deferred; never enters the fix loop |

## Acting on Feedback

- Fix Critical issues immediately.
- Fix Important issues before proceeding to the next task.
- Log Minor issues in the ledger for later; do not let them extend the fix loop.
- Push back with technical reasoning if the reviewer is wrong — do not implement a finding you believe is incorrect without raising it first (see `.ai-team/skills/receiving-code-review/SKILL.md`).

## Red Flags

- Skipping review because "it's simple."
- Proceeding with an unfixed Critical or Important issue.
- Reviewing the diff yourself inline instead of dispatching a reviewer — this burns the coordinator's own context budget on work a subagent should do.
- Pre-judging findings for the reviewer ("don't flag X") — let the reviewer raise it and adjudicate afterward.

## ai-team Integration

- Owned by `principal_engineer` / `senior_architect` in the reviewer role.
- Feeds `execution_discipline.review_severity` in `WORKFLOW.yaml` and the fix-loop entry condition in `.ai-team/skills/subagent-driven-development/SKILL.md`.
