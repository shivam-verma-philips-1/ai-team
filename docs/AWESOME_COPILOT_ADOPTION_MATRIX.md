# Awesome Copilot Adoption Matrix

Version: 4.3 awesome-copilot track
Date: 2026-08-02

## Purpose

Define the high-value skills and plugin patterns from github/awesome-copilot that should be adopted into ai-team, while preserving existing PLAN GATE behavior and security controls.

## Scope Decisions

- Source: github/awesome-copilot curated agents, skills, instructions, and plugins.
- Priority: governance, verification, and MCP security over domain-specific vertical packs.
- Stability rule: no changes to flow ordering or pre-approval implementation constraints.

## Priority Tiers

### Must-have (integrate now)

- agent-governance (skill)
  - Why now: aligns with your existing multi-agent control model and safety boundaries.
  - Owners: TECH_LEAD, SECURITY_ENGINEER.
  - Triggers: new agent behavior, tool-permission expansion, policy or trust-control changes.
  - Required evidence: explicit policy boundary notes and tool access rationale.
- agent-owasp-compliance (skill)
  - Why now: gives a repeatable compliance lens for agentic security risk review.
  - Owners: SECURITY_ENGINEER, PRINCIPAL_ENGINEER.
  - Triggers: pre-release hardening, architecture/security review requests.
  - Required evidence: ASI/OWASP risk mapping and mitigation checklist output.
- mcp-security-audit (skill)
  - Why now: protects MCP configuration surfaces (pinning, secrets handling, command safety).
  - Owners: SECURITY_ENGINEER, INFRASTRUCTURE_ENGINEER.
  - Triggers: any `.mcp.json` creation/update, server registration changes.
  - Required evidence: secure configuration review with findings and severity labels.
- mcp-implementation-security-review (skill)
  - Why now: secures MCP server/client code paths beyond config-level checks.
  - Owners: SECURITY_ENGINEER, SENIOR_ARCHITECT.
  - Triggers: MCP server implementation or major handler refactors.
  - Required evidence: file-level control validation for auth, validation, and rate limiting.
- github-actions-hardening (skill)
  - Why now: covers CI privilege and supply-chain risks not fully caught by generic review.
  - Owners: INFRASTRUCTURE_ENGINEER, SECURITY_ENGINEER.
  - Triggers: workflow additions or edits under `.github/workflows`.
  - Required evidence: token scope review, action pinning check, trigger privilege assessment.
- doublecheck (skill/plugin)
  - Why now: adds a practical hallucination and claim-verification layer for planning outputs.
  - Owners: TECH_LEAD, SENIOR_QA_ARCHITECT.
  - Triggers: high-risk synthesis, cross-source recommendations, release go/no-go summaries.
  - Required evidence: claim list plus supporting evidence links or conflict notes.

### Should-have (next phase candidate)

- suggest-awesome-github-copilot-skills (skill)
  - Why next: useful for ongoing discovery, but not required for immediate safety baseline.
  - Owner candidates: TECH_LEAD, REPO_ANALYST.
  - Promotion condition: recurring need to expand skill inventory with low duplication.
- ai-ready (skill)
  - Why next: can accelerate bootstrap artifacts, but requires careful merge with your current templates.
  - Owner candidates: TECH_LEAD, SENIOR_ARCHITECT.
  - Promotion condition: proven low-noise output in at least 2 pilot repositories.
- security-review (skill)
  - Why next: valuable broad scanner but should be tuned against your existing security workflow to avoid redundant output.
  - Owner candidates: SECURITY_ENGINEER, PRINCIPAL_ENGINEER.
  - Promotion condition: measurable defect catch-rate beyond current baseline.

### Deferred (phase later)

- Domain mega-packs (AWS/Azure/Power Platform/Salesforce specific plugins)
  - Deferral reason: too broad for core orchestration baseline; adopt per project domain.
  - Promotion criteria: domain demand plus named owner and verification path.
- Content and document transformation packs (convert-to-md, project-documenter, visual-pr)
  - Deferral reason: useful but secondary to immediate security/governance outcomes.
  - Promotion criteria: repeated artifact-generation demand and deterministic output checks.
- React version migration packs (react18-upgrade, react19-upgrade)
  - Deferral reason: high value but only when React migration work is active.
  - Promotion criteria: explicit migration project with test baseline and rollback strategy.

## Plugin Adoption Policy

- Prefer small focused skills over large bundled plugins by default.
- For plugin adoption, require:
  - security review of included items,
  - overlap review with existing ai-team prompts,
  - rollback path (remove/deactivate steps),
  - version pinning or immutable reference strategy when possible.

## File-Level Ownership Map

- WORKFLOW.github-copilot.yaml: source registry, must-have overlays, trigger mapping.
- README.md: docs reference and operator-facing summary.
- SECURITY_ENGINEER.prompt.md: security-skill trigger details when MCP/CI surfaces change.
- TECH_LEAD.prompt.md: source-selection and verification escalation routing.

## Validation Checklist

1. Existing PLAN GATE remains unchanged in all flow types.
1. Must-have awesome-copilot items are represented in routing metadata with clear triggers.
1. No deferred plugin is auto-activated without promotion gate sign-off.
1. Branch docs clearly distinguish baseline Anthropic integration from awesome-copilot upcoming track.

## Change Control

- Update this matrix for every promotion from Should-have or Deferred tiers.
- Log owner, date, demand signal, and verification evidence for each promotion.
