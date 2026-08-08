---
name: dispatching-parallel-agents
description: Use when facing 2+ independent problems that share no state or sequential dependency — dispatch one focused subagent per problem domain, concurrently.
---

# Dispatching Parallel Agents

## Overview

Delegate independent problems to isolated subagents with precisely crafted, self-contained instructions — never your own session history. This preserves your context for coordination and lets independent work happen concurrently instead of sequentially.

## When to Use

Use when: 2+ failures or tasks are independent (different files/subsystems, no shared state), and understanding one doesn't require the others' context.

Don't use when: failures are related (fixing one might fix the others), full system state understanding is required, or agents would edit the same files/resources.

## The Pattern

1. **Identify independent domains** — group failures/tasks by what's actually broken or owned; confirm they don't interact.
2. **Create focused agent tasks** — each gets a specific scope, a clear goal, explicit constraints ("don't touch other files"), and a stated expected output (a summary, not raw logs).
3. **Dispatch together** — issue all dispatches in the same turn/response; one per response is sequential, not parallel.
4. **Review and integrate** — read each summary, check for conflicting edits, run the full verification, integrate.

## Agent Prompt Structure

A good dispatch is: focused (one problem domain), self-contained (all context needed is included, not referenced), and specific about output (what should come back — status + evidence, not a narrative).

## Common Mistakes

| Mistake | Fix |
|---|---|
| "Fix all the tests" | Too broad — name the specific file/domain. |
| No context given | Paste the actual error messages and test names. |
| No constraints given | State explicitly what must NOT change. |
| Vague output request | Ask for a summary of root cause and changes made. |

## ai-team Integration

- Formalizes the existing `parallel_audit_contract` and `dispatching_parallel_agents`-style fan-out already used for `bug_parallel_analysis` / `story_parallel_analysis` / `task_parallel_analysis` in `WORKFLOW.yaml`.
- Owned by `tech_lead` (orchestrator role); every dispatched agent still emits the required `[AGENT: {role} | step: {step_id} | status: active]` participation header.
