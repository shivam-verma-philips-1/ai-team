---
name: writing-skills
description: Use when creating a new ai-team skill, editing an existing one, or verifying a skill works before it's referenced by a role prompt.
---

# Writing Skills

## Overview

Writing a skill follows the same discipline as `.ai-team/skills/test-driven-development/SKILL.md`, applied to process documentation: write a pressure scenario (test), watch the agent fail without the skill (RED), write the minimal skill that fixes it (GREEN), close loopholes found under testing (REFACTOR).

**Core principle:** if you never watched an agent fail without the skill, you don't know whether the skill teaches the right thing.

## What a Skill Is

A skill is a reusable reference for a proven technique, discipline, or pattern — not a narrative about how one past session solved one problem.

## SKILL.md Structure

```markdown
---
name: skill-name-with-hyphens
description: Use when [specific triggering conditions] — do NOT summarize the workflow here.
---

# Skill Name

## Overview
## When to Use (only if non-obvious)
## The process / rule / pattern
## Rationalization Table (discipline skills only)
## Red Flags (discipline skills only)
## ai-team Integration
```

Frontmatter rules: `name` matches the folder name exactly (letters, numbers, hyphens only); `description` starts with "Use when" and states triggering conditions ONLY, never a workflow summary. Combined frontmatter stays under 1024 characters; description under ~500.

## Why the Description Must Not Summarize the Workflow

If a description says "reviews the diff, checks style, approves," an agent may follow that one-line summary instead of reading the full skill — and skip steps the summary omitted. A description limited to *when this applies* forces the agent to read the actual process every time. This has been observed to cause a two-stage review to collapse into a single pass when the description carried a workflow summary.

## Match the Form to the Failure

| Baseline failure | Right form |
|---|---|
| Skips/violates a rule under pressure | Prohibition + Rationalization Table + Red Flags |
| Output has the wrong shape (bloated, buried verdict) | Positive recipe: state what the output IS, in order |
| Omits a required element | Structural: a required field/slot in the template |
| Behavior should depend on a condition | Conditional keyed to an observable predicate |

Avoid nuance clauses ("don't X unless it matters") — they reopen negotiation. Express a real exception as its own conditional on an observable fact.

## Testing a Skill

1. **RED** — run a realistic pressure scenario with a subagent, without the skill present. Record the exact rationalizations used, verbatim.
2. **GREEN** — write the skill targeting those specific rationalizations; nothing hypothetical. Re-run — the agent should now comply.
3. **REFACTOR** — new rationalization appears → add an explicit counter → re-test until it holds.

For simple wording changes, a lighter micro-test (single fresh-context sample, always including a no-guidance control, 5+ reps, manually reading every flagged match) is enough before a full pressure-scenario run.

## Checklist

- [ ] Frontmatter valid, `name` matches folder, description states triggers only
- [ ] Baseline (RED) failure captured before writing the skill
- [ ] Rationalization Table + Red Flags present for discipline-type skills
- [ ] Re-tested WITH the skill present — compliance confirmed
- [ ] `ai-team Integration` section states which role prompt(s) reference it

## ai-team Integration

- Owned by `tech_lead`; supersedes the informal skill-creator cycle for anything living in `.ai-team/skills/`.
- New/edited skills must pass `scripts/ci/Assert-SkillLibrary.ps1` before a role prompt is allowed to reference them.
