# AI Team Feature Development Skill

**Version**: 4.3  
**Purpose**: Adapt Claude's `feature-dev` plugin to ai-team so new feature work follows a structured discovery → exploration → clarification → architecture → approval flow before implementation.

---

## Why This Skill Exists

New feature requests often arrive underspecified. This skill keeps ai-team from jumping directly into implementation by forcing the same high-value checkpoints that Anthropic's `feature-dev` plugin emphasizes:

- understand the feature request first
- study the existing codebase and nearby patterns
- ask clarifying questions before design
- compare architecture options before coding
- preserve approval gates before implementation starts

---

## Skill Activation

Activate this skill when:

- the user explicitly says `feature-dev:` in the request
- the user asks to "run the feature-dev planning cycle"
- the request is a new feature or large story with unclear scope
- architecture trade-offs or cross-module changes are likely

Do not activate for one-line bug fixes or tightly scoped hotfixes.

---

## Copilot Adaptation

Claude's plugin uses `/feature-dev`. In GitHub Copilot chat, use natural-language triggers instead:

```text
feature-dev: Add OAuth login with Google and GitHub
```

or

```text
Run the feature-dev planning cycle for dashboard export filters
```

---

## AI Team Phase Mapping

### 1. Discovery

Tech Lead refines the request, identifies constraints, and confirms the feature objective.

### 2. Codebase Exploration

Repo Analyst and relevant specialists map similar features, architecture boundaries, and key files that must be understood first.

### 3. Clarifying Questions

If the request is underspecified, Tech Lead pauses and asks organized questions before architecture design proceeds.

### 4. Architecture Comparison

Tech Lead presents 2-3 implementation approaches with trade-offs and a recommendation:

- minimal changes
- clean architecture
- pragmatic balance

### 5. Approval Before Implementation

The skill never bypasses ai-team's PLAN GATE. Implementation starts only after the user replies `approve`.

### 6. Quality Review

Senior QA Architect validates the verification plan and implementation evidence.

### 7. Summary

Tech Lead summarizes what was built, which approach was chosen, and which files changed.

---

## Required Signals

When this skill is active, the plan should include:

1. codebase exploration summary
2. clarifying questions checkpoint (or explicit statement that ambiguity is resolved)
3. architecture option comparison with recommendation
4. PLAN GATE approval reminder before implementation

---

## Verification Expectations

For feature-dev requests, verify that:

1. implementation does not begin before PLAN GATE approval
2. clarifying questions are asked when requirements are incomplete
3. architecture options are compared before code changes are proposed
4. file-level change maps remain grounded in discovered codebase patterns

---

## Workflow Integration Notes

- Trigger owner: TECH_LEAD
- Supporting specialists: REPO_ANALYST, SENIOR_ARCHITECT, SENIOR_QA_ARCHITECT, SENIOR_DEV
- This skill augments Story and Task planning flows
- PLAN GATE semantics remain unchanged
