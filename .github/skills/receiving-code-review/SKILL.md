---
name: receiving-code-review
description: Use when receiving code review feedback, before implementing any suggestion — requires verification against the codebase, not performative agreement.
---

# Receiving Code Review

## Overview

**Core principle:** verify before implementing, ask before assuming, and respond with technical correctness rather than social comfort.

## The Response Pattern

1. **READ** — the complete feedback, without reacting.
2. **UNDERSTAND** — restate the requirement in your own words, or ask if it's unclear.
3. **VERIFY** — check the claim against the actual codebase.
4. **EVALUATE** — is it technically sound for *this* codebase, this platform, this version?
5. **RESPOND** — technical acknowledgment or reasoned pushback. No performative agreement.
6. **IMPLEMENT** — one item at a time, testing each before moving to the next.

## Forbidden Responses

Never: "You're absolutely right!", "Great point!", "Let me implement that now" before verification.

Instead: restate the technical requirement, ask a clarifying question, push back with reasoning if wrong, or simply implement and let the diff speak.

## Handling Unclear Feedback

If any item in a multi-item review is unclear, stop and ask about ALL unclear items before implementing ANY of them — partial understanding across related items risks an incoherent fix.

## YAGNI Check

When a reviewer suggests "implementing this properly" (more robust error handling, full config surface, etc.), grep the codebase for actual usage first. If the code path is unused, propose removing it instead of gold-plating it.

## When to Push Back

Push back when the suggestion breaks existing functionality, the reviewer lacks context you have, it violates YAGNI, or it's technically incorrect for this stack. Use technical reasoning and point at working tests/code — do not just disagree.

## Common Mistakes

| Mistake | Fix |
|---|---|
| Performative agreement | State the requirement, or just act. |
| Blind implementation | Verify against the codebase first. |
| Batch implementation without testing each | One item at a time, test each. |
| Assuming the reviewer is always right | Check whether it actually breaks something. |

## ai-team Integration

- Owned by `senior_dev` in the coder role, receiving findings from `requesting-code-review`.
- Applies during the fix-loop rounds defined in `.ai-team/skills/subagent-driven-development/SKILL.md`.
