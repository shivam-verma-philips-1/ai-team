---
name: subagent-driven-development
description: Use when executing an approved plan with independent tasks — dispatches a fresh implementer per task with a bounded, ledgered fix loop.
---

# Subagent-Driven Development

## Overview

Execute an approved plan by dispatching one fresh implementer subagent per task, reviewing after each task, and running one broad review at the end.

**Core principle:** fresh subagent per task + per-task review + bounded fix loop + one final whole-branch review = high quality without unbounded iteration.

**Prerequisite:** PLAN GATE approval already received. This skill never starts on an unapproved plan.

## Setup

- Resolve a per-plan workspace with `.ai-team/runtime/scripts/Initialize-PlanWorkspace.ps1 PLAN_FILE` — it prints the plan's ignored working directory under `.ai-team/runtime/work/<plan-slug>/`.
- The **progress ledger** at `<workspace>/progress.md` is the recovery map. Its first line names the plan file. A task line ending in `complete` is done — never re-dispatch it. Conversation memory does not survive compaction; the ledger and `git log` are the source of truth, not recollection.
- Read the plan once, note Global Constraints, create one todo per task.
- Scan for conflicts between tasks (or against Global Constraints) before dispatching Task 1; present any found as one batched question to the user.

## Model Selection

Use the least capable model that can do the job:
- **Mechanical tasks** (clear spec, 1-2 files): cheapest tier.
- **Integration/judgment tasks** (multi-file, debugging): standard tier.
- **Architecture/design decisions, and the final whole-branch review**: most capable tier.
- **Fix rounds 4-5**: escalate at least one tier above whatever implemented the task.

Always specify the model explicitly on dispatch — an unspecified model silently inherits the coordinator's (usually most expensive) tier.

## The Task Loop

1. **Dispatch the implementer.** Record `BASE` (current HEAD) first. Generate a task brief with `.ai-team/runtime/scripts/New-TaskBrief.ps1 PLAN_FILE N` and hand the implementer only the brief path plus anything the brief can't know (interfaces from earlier tasks, ambiguity resolutions). Never paste the whole plan or prior session history into the dispatch.
2. **Handle the report.** Implementer statuses: `DONE` → generate the review package and dispatch a reviewer. `DONE_WITH_CONCERNS` → read concerns, address correctness/scope issues before review. `NEEDS_CONTEXT` → supply it, re-dispatch. `BLOCKED` → assess: more context, more capable model, smaller task slice, or escalate to the user if the plan itself is wrong.
3. **Review the task** using `.ai-team/skills/requesting-code-review/SKILL.md`. Generate the diff with `.ai-team/runtime/scripts/New-ReviewPackage.ps1 PLAN_FILE BASE HEAD -TaskNumber N -RequirementsReference "<requirements or acceptance criteria>"` (never `HEAD~1` — it drops earlier commits in a multi-commit task).
4. **Fix loop** — triggers on any Critical/Important finding. **Capped at 5 rounds per task:**
   - Rounds 1-3: resume the same implementer with the open findings verbatim.
   - Rounds 4-5: dispatch a fresh implementer on a more capable model; tell it a prior implementer tried N times and to read the report file for context.
   - Every round: re-run the tests covering the change, append a fix report, then run one scoped re-review of only the fix diff.
   - **At round 5 if findings remain open:** adjudicate each yourself — park it with a ruling (if the point is contestable or nothing downstream depends on it) or, if it's real and load-bearing (a later task builds on it, or it reveals a plan defect), **STOP** and report BLOCKED to the user. Never silently discard a finding.
5. **Complete the task** — append a ledger line (`Task N: complete (commits <base>..<head>, review clean)` or `... <K> parked`), mark the todo complete, move to the next task.

## Final Review

Once all tasks are done, generate one review package for the whole branch and dispatch it on the most capable available model. If it returns findings, dispatch **one** fix subagent for the complete list (not one fixer per finding — that re-derives context per finding and costs more overall), then one scoped re-review of the fix wave. Residual load-bearing findings surface to the user via `.ai-team/skills/finishing-a-development-branch/SKILL.md`.

## Rationalization Table

| Excuse | Reality |
|---|---|
| "I'll fix it myself instead of dispatching" | Coordinator fixes skip review and pollute coordination context. Resume the implementer. |
| "One more round will converge" | Past round 5, it's structural — adjudicate and route, don't loop again. |
| "This finding is obviously wrong, I'll drop it" | Adjudicate only at the cap, and every ruling is a ledger entry. No silent discards. |

## ai-team Integration

- Maps to `execution_discipline.fix_loop` (`max_rounds: 5`) in `WORKFLOW.yaml` — distinct from `defaults.max_loops` (the analysis/confidence loop).
- Ledger writes go through `.ai-team/runtime/scripts/Write-ProgressLedger.ps1`.
- Owned by `tech_lead` (loop control) with `senior_dev` as implementer and `principal_engineer`/`senior_architect` as reviewer.
