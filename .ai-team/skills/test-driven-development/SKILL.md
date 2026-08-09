---
name: test-driven-development
description: Use when implementing any feature or bug fix, before writing implementation code — enforces RED-GREEN-REFACTOR discipline.
---

# Test-Driven Development

## Overview

Write the test first. Watch it fail. Write the minimal code to pass. Refactor with tests green.

**Core principle:** if you never watched the test fail, you don't know it tests the right thing.

## The Rule

```
NO PRODUCTION CODE WITHOUT A FAILING TEST FIRST
```

Code written before its test exists gets deleted, not kept "as reference" and not "adapted while writing the test after the fact." Start over from the test.

## When to Use

**Always:** new features, bug fixes, refactoring, behavior changes.

**Exceptions (require explicit sign-off from the user):** throwaway prototypes, generated code, configuration files.

## Red-Green-Refactor

1. **RED** — write one minimal test describing the expected behavior. One behavior, one clear name, real code (mock only if unavoidable).
2. **Verify RED** — run the test. Confirm it fails for the right reason (missing feature, not a typo). A test that passes immediately is testing existing behavior, not new behavior — fix the test.
3. **GREEN** — write the simplest code that passes. No extra flags, no speculative options, no unrelated cleanup.
4. **Verify GREEN** — run the full suite. Confirm the new test passes and nothing else broke.
5. **REFACTOR** — remove duplication, improve names, extract helpers. Tests stay green throughout; no new behavior is added here.
6. Repeat for the next behavior.

## Rationalization Table

| Excuse | Reality |
|---|---|
| "Too simple to test" | Simple code breaks too. The test takes seconds. |
| "I'll test after" | Tests written after the code pass immediately — proving nothing about whether they'd catch a real bug. |
| "Already manually tested it" | Manual testing has no record, doesn't re-run, and gets skipped under pressure. |
| "This is different because..." | It isn't. Delete the code and start with a failing test. |

## Red Flags — Stop and Start Over

- Code exists before its test.
- A new test passes on the first run.
- "Tests added later" as a plan step.
- Any framing that treats "spirit of TDD" as satisfied without the RED step actually observed.

## Verification Checklist

- [ ] Every new function/method has a test.
- [ ] Each test was watched failing, for the right reason, before implementation.
- [ ] Implementation is minimal — no unrequested behavior.
- [ ] Full suite passes, output is clean (no stray errors/warnings).
- [ ] Edge cases and error paths are covered.

Use `.ai-team/skills/verification-before-completion/SKILL.md` to confirm the GREEN and REFACTOR steps before marking the task ledger entry complete.

## ai-team Integration

- Owned by `senior_dev` (coder) for implementation and `senior_qa_architect` (tester) for verification evidence.
- Bug fixes must reproduce the symptom as a failing test before any fix is written (pairs with `systematic-debugging`).
