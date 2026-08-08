<!-- BEGIN AI-TEAM MANAGED BLOCK -->
# AI Team — GitHub Copilot Project Instructions

## Automatic activation

- For engineering requests, load `.ai-team/WORKFLOW.github-copilot.yaml` as the platform adapter.
- Follow `.ai-team/WORKFLOW.yaml` as the only canonical workflow for classification, routing, gates, and completion.
- Load only the role prompts named by the canonical workflow and consult `.ai-team/runtime/context/` before planning or implementation.
- Engineering requests are routed automatically; non-engineering conversation uses normal chat.

## Governance

- Require explicit user approval before implementation.
- Security sign-off is required before implementation.
- Preserve project-owned content outside this managed block.
- Run the canonical reviewer, tester, and verification phases before completion.
<!-- END AI-TEAM MANAGED BLOCK -->
