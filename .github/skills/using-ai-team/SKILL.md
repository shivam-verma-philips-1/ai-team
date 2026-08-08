---
name: using-ai-team
description: Use when a session starts, and again after context compaction — establishes that relevant skills must be checked and invoked before any response, including clarifying questions.
---

# Using AI Team Skills

## The Rule

Check for a relevant skill in `.ai-team/skills/` before any response or action — including clarifying questions, codebase exploration, or file checks. If it turns out not to apply, that's fine; but the check happens first, not after.

If there is even a small chance a skill applies to the current request, invoke it. This is not a suggestion to weigh against convenience.

## Skill Priority

When multiple skills apply, process skills (`brainstorming`, `systematic-debugging`, `writing-plans`) run before implementation-detail skills — they set the approach that the others execute within.

- "Let's build X" → `.ai-team/skills/brainstorming/SKILL.md` first, then implementation skills.
- "Fix this bug" → `.ai-team/skills/systematic-debugging/SKILL.md` first, then domain-specific skills.

## Red Flags — These Thoughts Mean Stop

| Thought | Reality |
|---|---|
| "This is just a simple question" | Questions are tasks. Check for a skill first. |
| "Let me explore the codebase first" | Skills tell you HOW to explore. Check first. |
| "I remember this skill" | Skills evolve. Read the current version. |
| "This doesn't need a formal skill" | If a skill exists for it, use it. |
| "I'll just do this one thing first" | Check before doing anything, not after. |

## User Instructions Take Precedence

Explicit user instructions and repository instruction files (AGENTS.md, `.github/copilot-instructions.md`) take precedence over skills, which in turn override default unguided behavior. Skip a skill only when the user has explicitly told you to.

## ai-team Integration

- This is the bootstrap skill referenced by the session-start hook (`.ai-team/runtime/scripts/Invoke-SessionStartHook.ps1`) and, where the harness has no session-start hook event, by the managed block in `AGENTS.md` / `.github/copilot-instructions.md`.
- Does not apply to a dispatched subagent executing one bounded task from a brief — that subagent follows its brief, not this bootstrap.
