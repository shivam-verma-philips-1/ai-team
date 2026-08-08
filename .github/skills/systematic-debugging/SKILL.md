---
name: systematic-debugging
description: Use when encountering any bug, test failure, or unexpected behavior, before proposing a fix — requires root-cause investigation first.
---

# Systematic Debugging

## Overview

**Core principle:** find the root cause before attempting any fix. A fix aimed at a symptom is not a fix.

## The Rule

```
NO FIXES WITHOUT ROOT-CAUSE INVESTIGATION FIRST
```

Phase 1 must complete before any fix is proposed — especially under time pressure, where guessing feels fastest but costs the most in rework.

## The Four Phases

### Phase 1: Root Cause Investigation
- Read every error message and stack trace completely — do not skip past warnings.
- Reproduce the failure consistently. If it can't be reproduced reliably, gather more evidence before guessing.
- Check recent changes: diffs, new dependencies, config/environment drift.
- In multi-component systems, instrument each boundary (what enters, what exits, what state) before proposing a fix — this reveals *which* component fails, not just that something failed.
- Trace bad values backward through the call stack to their origin; fix at the source, not at the point where the symptom surfaces.

### Phase 2: Pattern Analysis
- Find a working example of the same pattern elsewhere in the codebase.
- Compare the broken case against it line by line — list every difference, however small.
- Understand the dependencies, config, and assumptions the working pattern relies on.

### Phase 3: Hypothesis and Testing
- State a single hypothesis explicitly: "I think X is the root cause because Y."
- Test it with the smallest possible change — one variable at a time.
- Confirmed → proceed to Phase 4. Not confirmed → form a new hypothesis; do not stack a second fix on top of the first.

### Phase 4: Implementation
- Write a failing test that reproduces the bug first (use `.ai-team/skills/test-driven-development/SKILL.md`).
- Implement one fix addressing the confirmed root cause — no bundled refactoring, no "while I'm here" changes.
- Verify with `.ai-team/skills/verification-before-completion/SKILL.md` before claiming the bug is fixed.
- If the fix doesn't work: return to Phase 1 with the new information. **After 3 failed fix attempts, stop** — this is a signal of an architectural problem, not a hypothesis problem. Escalate to the user before attempting a fourth fix.

## Red Flags — Stop and Return to Phase 1

- "Quick fix now, investigate later."
- "Just try changing X and see."
- Proposing a fix before tracing data flow to its source.
- A third fix attempt on the same symptom.
- Each fix reveals a new symptom somewhere else — that's an architecture problem, not a bug.

## Rationalization Table

| Excuse | Reality |
|---|---|
| "Issue is simple, skip the process" | Simple issues have root causes too; the process is fast for simple bugs. |
| "Emergency, no time to investigate" | Guess-and-check thrashing is slower than one systematic pass. |
| "One more fix attempt" (after 2+ failures) | 3+ failures means question the architecture, not try again. |

## ai-team Integration

- Owned by `principal_engineer` (hypothesis ranking) and `senior_dev` (evidence gathering, implementation).
- Pairs with `test-driven-development`: the reproduction step in Phase 4 IS the RED step.
- The 3-fix architecture-escalation rule feeds `WORKFLOW.yaml` `loop_control.hard_stop_when` — treat it as a hard stop requiring `tech_lead` escalation, not a silent retry.
