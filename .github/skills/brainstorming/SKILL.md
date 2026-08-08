---
name: brainstorming
description: Use when a request involves new features, unclear scope, or a rough idea that needs a validated design before planning starts.
---

# Brainstorming Ideas Into Designs

## Overview

Turn a rough idea into a validated design through one-question-at-a-time dialogue, before any plan or code exists.

<HARD-GATE>
Do not invoke `writing-plans`, scaffold a project, or write any code until a design has been presented and the user has approved it. This applies regardless of how simple the request looks — "too simple to need a design" is the most common source of wasted work, because unexamined assumptions hide in small requests too.
</HARD-GATE>

## The Process

1. **Explore project context** — check existing files, docs, recent commits before asking anything.
2. **Scope check** — if the request spans multiple independent subsystems, say so immediately and propose decomposing into separate specs rather than spending questions refining a project that needs to be split first.
3. **Ask clarifying questions, one at a time** — prefer multiple-choice framing when possible; focus on purpose, constraints, and success criteria. One topic per message.
4. **Propose 2-3 approaches** with trade-offs, lead with a recommendation and reasoning. Apply YAGNI — strip unnecessary features from every option.
5. **Present the design in sections**, scaled to complexity (a sentence for simple parts, up to ~250 words for nuanced ones). Ask after each section whether it looks right before continuing. Cover architecture, components, data flow, error handling, and testing approach.
6. **Write the design doc** to a dated path (e.g. `docs/specs/YYYY-MM-DD-<topic>-design.md`) and note it in the plan.
7. **Spec self-review** — scan for placeholders/TBDs, internal contradictions, ambiguous requirements, and scope creep. Fix inline.
8. **User review gate** — ask the user to review the written spec file before moving on. Wait for approval or requested changes.
9. **Transition** — once approved, the only next step is `.ai-team/skills/writing-plans/SKILL.md`. Do not jump to any implementation skill directly from brainstorming.

## Red Flags — Stop and Get Approval First

- Starting to write code or scaffold files before the design is presented.
- Treating "this is simple" as a reason to skip presenting the design.
- Asking multiple unrelated questions in a single message.
- Moving to `writing-plans` before the user has reviewed the written spec file.

## ai-team Integration

- Owned by `tech_lead` and `senior_architect`; feeds the pre-PLAN-GATE discovery phase for Story/Task flows in `WORKFLOW.yaml`.
- The design doc produced here becomes an input to the `requirements_doc_bundle` required for story/task work — it does not replace the PLAN GATE, it precedes it.
- Triggered by: rough idea, unclear scope, or an explicit request to think through a problem before code is written.
