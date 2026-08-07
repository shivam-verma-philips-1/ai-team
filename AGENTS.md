<!-- BEGIN AI-TEAM MANAGED BLOCK -->
# AI Team — Codex Project Instructions

## Automatic activation

- When `ai-team/WORKFLOW.codex.yaml` exists, automatically use AI Team for engineering work: bugs, stories, tasks, features, refactoring, hotfixes, architecture, code review, testing, security, performance, infrastructure, and UI/UX changes.
- Do not require the user to mention AI Team. A normal engineering request is sufficient.
- Answer non-engineering conversation and explanation-only questions normally without starting the multi-agent workflow.

## Canonical contract

1. Read `ai-team/WORKFLOW.codex.yaml` for Codex-specific activation and execution bindings.
2. Read `ai-team/WORKFLOW.yaml` as the only canonical source for work classification, role routing, gates, prompts, and completion rules.
3. Load only the relevant role prompts named in the canonical `prompt_sources` map.
4. Consult `ai-team/runtime/context/` before planning or implementation; initialize or refresh it when required by the canonical lifecycle rules.

Do not copy, reconstruct, or independently reinterpret the canonical workflow inside this file.

## Orchestration

- Classify the engineering request using the canonical workflow and select the smallest sufficient roster.
- Delegate independent, read-heavy analysis to Codex subagents using the roles and prompt sources selected by the workflow.
- Give every subagent a concrete bounded task, wait for all dispatched agents, and synthesize their findings in the primary chat.
- Keep write ownership explicit and avoid parallel edits to overlapping files.
- Security sign-off is mandatory before implementation.

## Session Bootstrap

- At the start of every session, and again after any context compaction, apply `ai-team/skills/using-ai-team/SKILL.md`: check `ai-team/skills/` for a relevant skill before any response, including clarifying questions.
- Process skills (`brainstorming`, `systematic-debugging`, `writing-plans`) take priority over implementation-detail skills when both apply.

## Mandatory PLAN GATE

- Before approval, perform read-only discovery and produce the complete plan required by `ai-team/WORKFLOW.yaml`.
- Do not create, edit, delete, move, format, generate, stage, commit, or otherwise mutate project files before the user explicitly replies `approve` to the current AI Team plan.
- After presenting the PLAN GATE, stop and wait. A request to implement that has not yet approved the AI Team plan does not bypass this gate.
- If the user asks to revise the plan, update it and present a new PLAN GATE; prior approval does not carry over to a materially changed plan.

## Approved implementation and completion

- After explicit approval, implement only the approved scope.
- Run the canonical reviewer and tester phases and provide verification evidence before declaring completion.
- Never weaken the security sign-off, PLAN GATE, or verification requirements in a platform adapter.
<!-- END AI-TEAM MANAGED BLOCK -->
