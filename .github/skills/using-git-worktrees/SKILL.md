---
name: using-git-worktrees
description: Use when implementation is about to start on an approved plan — creates an isolated workspace and verifies a clean test baseline before any code changes.
---

# Using Git Worktrees

## Overview

Implementation never starts directly on `main`/`master` without the user's explicit consent. An isolated workspace keeps in-progress work reviewable and disposable.

## Process

1. Confirm the target branch. If none was specified and the current branch is `main`/`master`, ask for explicit consent before proceeding there, or create a feature branch.
2. **Preferred (POSIX/macOS/Linux runtimes):** `git worktree add <path> -b <branch-name>` to create an isolated working directory that doesn't disturb the coordinator's own checkout.
3. **Windows fallback (default for this repo):** `git worktree` has known friction on some Windows/PowerShell setups — fall back to a plain feature branch in-place (`git checkout -b <branch-name>`) when worktree creation fails or the runtime is Windows-only. State explicitly which mode was used.
4. Run the project's existing test command once on the fresh branch/worktree to confirm a clean baseline before any implementation begins. A pre-existing failure here belongs to the codebase, not the upcoming change — surface it before starting.
5. Record the workspace/branch path in the plan's ledger (see `.ai-team/skills/subagent-driven-development/SKILL.md`) so later steps and subagents know where to operate.

## Red Flags

- Starting implementation on `main`/`master` without asking first.
- Skipping the clean-baseline test run — a later failure becomes ambiguous (pre-existing vs. newly introduced).
- Multiple plans sharing one workspace — each plan gets its own worktree/branch and its own ledger.

## ai-team Integration

- Owned by `senior_dev` (coder role); runs at the start of `*_implementation` steps in `WORKFLOW.yaml`, after PLAN GATE approval.
- Feeds `execution_discipline.branch_lifecycle` in `WORKFLOW.yaml`.
- Completion is handled by `.ai-team/skills/finishing-a-development-branch/SKILL.md`.
