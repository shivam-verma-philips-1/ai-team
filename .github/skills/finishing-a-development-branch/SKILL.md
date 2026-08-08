---
name: finishing-a-development-branch
description: Use when all tasks in a plan are complete and reviewed — verifies tests, then presents merge/PR/keep/discard options before closing the work.
---

# Finishing a Development Branch

## Overview

Closes out an implementation branch/worktree deliberately instead of leaving it dangling or merging without a final check.

## Process

1. Run the full verification suite one more time on the final state (`.ai-team/skills/verification-before-completion/SKILL.md`) — confirm the whole-branch review from `.ai-team/skills/subagent-driven-development/SKILL.md` is clean and any fix wave is merged.
2. Present the user with explicit options, do not default silently to one:
   - **Merge** to the target branch.
   - **Open a PR** for external review.
   - **Keep** the branch/worktree as-is for later continuation.
   - **Discard** the branch/worktree (only with explicit confirmation — this is a destructive, hard-to-reverse action).
3. On merge or PR: confirm the delivery gate state (`.ai-team/runtime/delivery-gate-state.json`) reflects security sign-off and verification evidence before proceeding.
4. On confirmed completion: delete the plan's `.ai-team/runtime/work/<plan-slug>/` workspace — git history is now the record. Never touch a sibling plan's workspace.

## Red Flags

- Merging without re-running verification on the final state.
- Deleting a worktree/branch without explicit user confirmation.
- Leaving the plan workspace in place indefinitely after a merge (stale ledgers accumulate and confuse future runs).

## ai-team Integration

- Owned by `senior_dev` (coder) with `tech_lead` sign-off on the merge/PR/keep/discard decision.
- Any destructive step (branch deletion, workspace deletion) follows the operational-safety rule: ask before proceeding, never as a shortcut.
