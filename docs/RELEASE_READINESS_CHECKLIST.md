# AI Team v4.4 Release Readiness Checklist

**Purpose**: Final go/no-go checklist for releasing ai-team as a shared-root orchestration package for multi-repo workspaces.

## Scope

- Shared root `.ai-team/` deployment model
- Existing project adoption path
- New project bootstrap path
- Multi-repo dependency intelligence
- Security and compliance gate integrity

## Contract Completeness

- [ ] `WORKFLOW.github-copilot.yaml` version is `4.4`
- [ ] Workflow contains all 5 flows: bug, story, task, refactoring, hotfix
- [ ] Workflow roles include optional specialists: performance + infrastructure
- [ ] `TECH_LEAD.prompt.md` supports all 5 work types
- [ ] `REPO_ANALYST.prompt.md` includes .NET/Go/Rust/Python discovery patterns
- [ ] `SENIOR_ARCHITECT.prompt.md` consumes `base/cross-project-dependencies.md`

## Plan Gate Integrity

- [ ] No implementation steps occur before explicit user approval
- [ ] Security sign-off remains mandatory input to planning
- [ ] Missing required agent triggers confidence penalty and redispatch
- [ ] Parallel agent audit table includes required and conditional rows

## Multi-Repo Readiness

- [ ] Shared-root model documented in `README.md`
- [ ] Existing-project adoption track documented in `docs/SETUP_GUIDE.md`
- [ ] New-project bootstrap track documented in `docs/SETUP_GUIDE.md`
- [ ] Cross-project dependency sequencing guidance exists in prompts/docs

## Documentation Quality

- [ ] Current-state docs reflect v4.4 terminology
- [ ] Historical docs are clearly marked as historical where retained
- [ ] README links point to active setup/testing/verification assets
- [ ] Testing checklist reflects current agent and flow counts

## Verification and Testing Evidence

- [ ] Consistency search completed for stale contract terms
- [ ] Workflow/Prompt static contract checks completed
- [ ] Documentation consistency checks completed
- [ ] Verification report captured with pass/fail outcomes
- [ ] `ai-team-ci-verification` workflow passed on PR and latest `master` merge
- [ ] Executable test coverage is >= 90%
- [ ] Aggregate rule-check coverage is >= 90%
- [ ] `ai-team-self-review` workflow produced latest improvement report artifact

## Go / No-Go

- [ ] GO: All required checks above are complete
- [ ] NO-GO: Any required check failed

### Sign-off

- Release owner: ______________________
- Date: ______________________
- Decision: GO / NO-GO
- Notes: ______________________
