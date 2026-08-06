# Anthropic Skills Adoption Matrix

Version: 4.4
Date: 2026-08-02

## Purpose

This document defines which Anthropic and external skill repositories are integrated into ai-team now, which are deferred, who owns each integration, and what evidence is required before promoting deferred skills.

## Scope Decisions

- API strategy: Anthropic-first for Claude integration tasks.
- Orchestration stability: Preserve existing PLAN GATE and flow ordering.
- Artifact-heavy skills: Deferred to a later release phase.

## Priority Tiers

### Must-have (integrate now)

- feature-dev
  - Why now: Strong fit for ai-team because it reinforces planning-first behavior for new feature work without changing approval gates.
  - Owners: TECH_LEAD, SENIOR_ARCHITECT, SENIOR_QA_ARCHITECT.
  - Triggers: New feature/story requests, explicit `feature-dev:` requests, architecture-heavy tasks with unclear scope.
  - Required evidence: Codebase exploration summary, clarifying-question checkpoint, architecture option comparison, approval-before-implementation reminder.
- frontend-design
  - Why now: Prevents generic UI output and improves product-specific UX quality.
  - Owners: SENIOR_UI_UX_ENGINEER, SENIOR_QA_ARCHITECT.
  - Triggers: UI redesign, visual refresh, user-facing changes.
  - Required evidence: Subject grounding, two-pass critique, UI verification checks.
- webapp-testing
  - Why now: Improves reliability of dynamic UI bug verification.
  - Owner: SENIOR_QA_ARCHITECT.
  - Triggers: Browser/runtime bugs, selector uncertainty, JS-driven state.
  - Required evidence: Reconnaissance-then-action plan and runtime selector evidence.
- mcp-builder
  - Why now: Standardizes MCP server/tool quality and scalability.
  - Owners: SENIOR_ARCHITECT, INFRASTRUCTURE_ENGINEER.
  - Triggers: MCP server build or extension tasks.
  - Required evidence: Tool schema quality, transport rationale, evaluation checklist.
- skill-creator
  - Why now: Improves reusable prompt and skill lifecycle rigor.
  - Owner: TECH_LEAD.
  - Triggers: Requests to create or refine team skills/workflows.
  - Required evidence: Intent capture, trigger definition, test prompt set.
- claude-api
  - Why now: Reduces API drift and implementation errors for Anthropic work.
  - Owners: PRINCIPAL_ENGINEER, SENIOR_DEV.
  - Triggers: Claude/Anthropic API integration or migration.
  - Required evidence: Provider-marker checks and model/version guardrails.
- ui-ux-pro-max
  - Why now: Adds stronger design-system generation and domain-aware UX reasoning for polished UI delivery.
  - Owners: SENIOR_UI_UX_ENGINEER, SENIOR_QA_ARCHITECT.
  - Triggers: High-fidelity UI redesign or industry-specific UX direction.
  - Required evidence: Design system rationale and industry-specific interaction rule checks.
- stop-slop
  - Why now: Improves user-facing copy by removing repetitive AI-writing artifacts and structural clichés.
  - Owners: SENIOR_UI_UX_ENGINEER, SENIOR_QA_ARCHITECT.
  - Triggers: Content quality hardening for user-visible text, docs, or microcopy.
  - Required evidence: Slop-pattern audit and readability scorecard evidence.
- context-engineering
  - Why now: Provides production-grade context-window, memory, tooling, and evaluation patterns for agent systems.
  - Owners: TECH_LEAD, SENIOR_ARCHITECT, PRINCIPAL_ENGINEER.
  - Triggers: Agent orchestration/context-window strategy, memory architecture, tool surface design, or evaluation harness decisions.
  - Required evidence: Context budget strategy and evaluation harness checks.
- obsidian
  - Why now: Enables structured, linked knowledge management in Obsidian Flavored Markdown for ADRs, runbooks, and project knowledge bases.
  - Source: kepano/obsidian-skills (obsidian-markdown, obsidian-bases, json-canvas, defuddle sub-skills).
  - Owners: REPO_ANALYST, SENIOR_DEV.
  - Triggers: Obsidian vault documentation, ADR creation, knowledge base management, wikilinks, .base views, .canvas files, web content extraction.
  - Required evidence: Valid frontmatter, wikilinks resolved, vault path stated.
  - Skill doc: docs/OBSIDIAN_SKILL.md
- persistent-memory
  - Why now: Reduces cold-start latency and prevents re-derivation of prior session findings by persisting and compressing session observations across sessions.
  - Source: thedotmack/claude-mem (3-layer retrieval pattern, session summary compression).
  - Owners: REPO_ANALYST, TECH_LEAD.
  - Triggers: Session start with prior history, context staleness warning, explicit recall request.
  - Required evidence: Memory search announced, 3-layer retrieval followed, prior decisions surfaced.
  - Skill doc: docs/PERSISTENT_MEMORY_SKILL.md
- brainstorming
  - Why now: Prevents premature implementation by anchoring design in validated intent before the PLAN GATE fires.
  - Source: https://github.com/obra/superpowers
  - Owners: TECH_LEAD, SENIOR_ARCHITECT.
  - Triggers: Rough idea or design ambiguity before coding; user wants to think through a problem first.
  - Required evidence: Clarifying questions answered, design document produced, sections validated by user before planning proceeds.
- test-driven-development
  - Why now: Enforces RED-GREEN-REFACTOR discipline and prevents untested code from entering the codebase.
  - Source: https://github.com/obra/superpowers
  - Owners: SENIOR_QA_ARCHITECT, SENIOR_DEV.
  - Triggers: Any new feature, bug fix, or code change requiring test coverage.
  - Required evidence: Failing test (RED) confirmed before implementation; green after minimal code; refactor applied with tests still passing.
- systematic-debugging
  - Why now: Provides a structured 4-phase root-cause process for non-obvious or intermittent bugs.
  - Source: https://github.com/obra/superpowers
  - Owners: PRINCIPAL_ENGINEER, SENIOR_DEV.
  - Triggers: Non-obvious bug, unknown root cause, or intermittent/hard-to-reproduce failure.
  - Required evidence: Hypothesis list, evidence gathered per hypothesis, root cause confirmed, defense-in-depth applied.
- llm-council
  - Why now: Delivers multi-perspective pressure-testing for high-stakes decisions, filling the gap between single-agent analysis and committee review.
  - Source: https://github.com/aiwithremy/claude-skills-llm-council, https://mcpmarket.com/tools/skills/agent-council
  - Owners: TECH_LEAD, SENIOR_ARCHITECT, PRINCIPAL_ENGINEER.
  - Triggers: User says "council this", "war room this", "pressure-test this", or "stress-test this"; complex architectural trade-off with multiple options.
  - Required evidence: 5 advisor perspectives collected in parallel, anonymous peer-review round completed, chairman verdict with clear recommendation and one next step.
- playwright
  - Why now: Extends webapp-testing with a deterministic browser automation layer for end-to-end UI verification.
  - Source: https://github.com/lackeyjb/playwright-skill
  - Owner: SENIOR_QA_ARCHITECT.
  - Triggers: Browser automation, end-to-end UI test, interaction replay, screenshot comparison, or form/flow verification in a real browser.
  - Required evidence: Headed/headless mode declared, selector evidence captured, automation script produced, pass/fail evidence recorded.

### Should-have (next phase candidate)

- web-artifacts-builder
  - Why next: Useful for complex interactive artifacts but not core to base orchestration.
  - Owner candidates: SENIOR_UI_UX_ENGINEER, SENIOR_DEV.
  - Promotion condition: Repeated demand for rich artifact generation and stable packaging verification.

### Deferred (phase later)

- docx
  - Deferral reason: Valuable but outside immediate orchestration hardening.
  - Promotion criteria: 3+ recurring Word deliverable requests plus deterministic verification path.
- pdf
  - Deferral reason: Similar to docx and adds dependency and verification overhead.
  - Promotion criteria: 3+ recurring PDF workflows with repeatable test checklist.
- pptx
  - Deferral reason: High complexity and specialized QA burden.
  - Promotion criteria: Demonstrated business need plus template-safe QA automation.
- xlsx
  - Deferral reason: Formula/recalc complexity requires strict guardrails.
  - Promotion criteria: Stable spreadsheet validation workflow and demand signal.
- theme-factory
  - Deferral reason: Styling utility with lower core impact.
  - Promotion criteria: Consistent multi-artifact theming requirement.
- brand-guidelines
  - Deferral reason: Anthropic-specific branding, not universal for all teams.
  - Promotion criteria: Explicit organization preference for Anthropic branding.
- canvas-design
  - Deferral reason: Creative output with low relevance to core engineering flow.
  - Promotion criteria: Repeated static design artifact use cases.
- algorithmic-art
  - Deferral reason: Creative and niche relative to engineering execution.
  - Promotion criteria: Clear product use case plus acceptance tests.
- slack-gif-creator
  - Deferral reason: Niche internal communications output.
  - Promotion criteria: Regular Slack GIF deliverable demand.
- internal-comms
  - Deferral reason: Useful writing support but outside engineering execution control path.
  - Promotion criteria: Sustained internal communications generation requests.

## File-Level Ownership Map

- TECH_LEAD.prompt.md: feature-dev and skill-creator orchestration hooks, obsidian + persistent-memory routing, context-engineering orchestration triggers, brainstorming routing, llm-council routing
- SENIOR_UI_UX_ENGINEER.prompt.md: frontend-design behavior contract, ui-ux-pro-max and stop-slop design/copy quality guidance
- SENIOR_QA_ARCHITECT.prompt.md: webapp-testing runtime verification strategy, playwright automation integration, test-driven-development cycle, ui/copy quality verification evidence for ui-ux-pro-max and stop-slop
- SENIOR_ARCHITECT.prompt.md: mcp-builder architecture rules, brainstorming design validation, llm-council architecture perspective
- INFRASTRUCTURE_ENGINEER.prompt.md: mcp-builder delivery and operational gates
- PRINCIPAL_ENGINEER.prompt.md: claude-api analysis and drift guards, systematic-debugging hypothesis and root-cause process, llm-council technical perspective
- SENIOR_DEV.prompt.md: claude-api implementation guardrails, test-driven-development implementation, systematic-debugging evidence gathering, obsidian documentation output
- REPO_ANALYST.prompt.md: persistent-memory capture and retrieval, obsidian vault context
- WORKFLOW.yaml: centralized, platform-neutral skill routing metadata
- docs/OBSIDIAN_SKILL.md: obsidian skill specification (sub-skills, design contract, quality bar)
- docs/PERSISTENT_MEMORY_SKILL.md: persistent memory skill specification (3-layer retrieval, storage, integration)

## Validation Checklist

1. Workflow self-test still returns PASS with no pre-approval code generation.
2. Each Must-have skill has at least one explicit trigger and expected output signal in prompts/workflow.
3. PLAN GATE semantics unchanged across bug/story/task/refactor/hotfix flows.
4. Feature-dev requests force discovery, clarifying questions, and architecture comparison before implementation starts.
5. Documentation links remain consistent with implemented skill routing.

## Change Control

- Update this matrix when a deferred skill is promoted.
- Record date, reason, owners, and validation evidence for each promotion.

## Deferred Skill Promotion Gate

Use this gate before moving any skill from Deferred to active workflow routing.

1. Demand signal is present: at least 3 repeated real requests in the same skill category.

1. Deterministic verification exists: a repeatable pass/fail checklist exists for expected outputs.

1. Ownership is explicit: assign one primary owner role and one secondary reviewer role.

1. Safety contract is preserved: no change to PLAN GATE ordering and no pre-approval code generation path introduced.

1. Required sign-offs are collected: TECH_LEAD and SENIOR_QA_ARCHITECT always, and SECURITY_ENGINEER when data handling, credentials, or external integrations are in scope.

1. Promotion implementation steps are completed: update role prompt files, update workflow routing metadata, update this matrix and README references, then run workflow self-test and capture evidence.
