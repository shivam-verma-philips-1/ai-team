---
name: verification-before-completion
description: Use when about to claim work is complete, fixed, or passing, before committing, creating a PR, or moving to the next task — requires running verification commands and reading their output before making any success claim.
---

# Verification Before Completion

## Overview

**Core principle:** evidence before claims, always. A claim made without fresh evidence is a guess wearing the clothes of a fact.

## The Rule

```
NO COMPLETION CLAIM WITHOUT FRESH VERIFICATION EVIDENCE
```

If the verification command has not been run in this turn, the claim cannot be made — not "should pass," not "looks right," not "probably fixed."

## The Gate Function

Before any status claim or expression of satisfaction:

1. **IDENTIFY** — what command proves this claim?
2. **RUN** — execute the full command, fresh, not a cached or prior result.
3. **READ** — full output, exit code, failure count.
4. **VERIFY** — does the output actually confirm the claim? If no, state the real status. If yes, state the claim with the evidence attached.
5. **ONLY THEN** — make the claim.

Skipping any step is not a shortcut — it is an unverified assertion presented as fact.

## Common Failures

| Claim | Requires | Not sufficient |
|---|---|---|
| Tests pass | Fresh test command output, 0 failures | Previous run, "should pass" |
| Linter clean | Linter output, 0 errors | Partial check, extrapolation |
| Build succeeds | Build command, exit 0 | Linter passing, logs "look good" |
| Bug fixed | Original symptom re-tested, now passes | Code changed, assumed fixed |
| Task/agent completed | Diff or file state shows the change | Agent or subagent reports "success" |
| Requirements met | Line-by-line checklist against the plan | "Tests passing" alone |

## Red Flags — Stop and Verify

- Wording like "should", "probably", "seems to"
- Satisfaction expressed before verification ("Done!", "That should do it!")
- About to commit, push, or open a PR without a fresh run
- Trusting a subagent's self-reported success without checking its diff
- "Just this once, I'm confident"

## Rationalization Table

| Excuse | Reality |
|---|---|
| "Should work now" | Run the verification. Confidence is not evidence. |
| "The linter passed" | Linter is not the compiler, and neither is the test suite. |
| "Agent reported success" | Verify independently against the actual diff or file state. |
| "Partial check is enough" | Partial checks confirm nothing about the rest. |
| "I'm confident" | Confidence and evidence are different things. |

## When to Apply

Always, before: any completion/fix/passing claim, committing, opening a PR, marking a task or ledger entry complete, or handing control back after a subagent delegation.

## ai-team Integration

- `tester` (senior_qa_architect) applies this gate before any `pass_condition` in `WORKFLOW.yaml` is marked satisfied.
- `execution_discipline.verification_gate` in `WORKFLOW.yaml` references this skill as its behavior contract.
- Ledger entries written by `.ai-team/runtime/scripts/Write-ProgressLedger.ps1` must cite the command run, not just "verified".
