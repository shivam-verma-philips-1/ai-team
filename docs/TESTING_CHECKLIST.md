# AI Team Testing Checklist — v5.0

**Purpose**: Verify all ai-team components work correctly before deploying to production or new projects.  
**Estimated Time**: 60–90 minutes (30–45 minutes for Phases 0–19; +30–45 minutes for Phases 0.5, 20, 21)  
**Prerequisites**: VS Code, ai-team folder in workspace, MCP servers configured

---

## Pre-Test Verification

### ✅ 1. MCP Connectivity Check

**Action**: Open VS Code and run:
```
User prompt:   Show available MCP servers
Expected:      Copilot lists configured servers (github, sonarqube, azure-devops, etc.)
```

**Verify**:
- [ ] GitHub MCP is listed
- [ ] SonarQube MCP is listed (if configured)
- [ ] Azure DevOps MCP is listed (if configured)

**If any MCP is missing**: Configure it in `.vscode/mcp.json` before continuing.

---

### ✅ 2. Workspace Structure Check

**Action**: Verify these files exist:
```
workspace-root/
  .github/
    copilot-instructions.md            ← MUST exist
  .ai-team/
    TECH_LEAD.prompt.md                 ← MUST exist
    REPO_ANALYST.prompt.md              ← MUST exist
    SECURITY_ENGINEER.prompt.md         ← MUST exist
    SENIOR_ARCHITECT.prompt.md          ← MUST exist
    PRINCIPAL_ENGINEER.prompt.md        ← MUST exist
    SENIOR_QA_ARCHITECT.prompt.md       ← MUST exist
    SENIOR_DEV.prompt.md                ← MUST exist
    SENIOR_UI_UX_ENGINEER.prompt.md     ← MUST exist
    PERFORMANCE_ENGINEER.prompt.md      ← MUST exist
    INFRASTRUCTURE_ENGINEER.prompt.md   ← MUST exist
    WORKFLOW.yaml                       ← MUST exist; canonical contract
    WORKFLOW.codex.yaml                 ← MUST exist; thin Codex adapter
    WORKFLOW.github-copilot.yaml        ← MUST exist; thin Copilot adapter
  .ai-team/runtime/context/                    ← CREATE if missing
  .ai-team/runtime/context/README.md          ← SHOULD exist after bootstrap
  .ai-team/runtime/context/ai-team-context-manifest.md ← SHOULD exist after bootstrap
```

**Verify**:
- [ ] All 10 agent prompt files exist in `.ai-team/`
- [ ] `.github/copilot-instructions.md` exists
- [ ] `.ai-team/runtime/context/` folder exists (create if missing)
- [ ] `.ai-team/runtime/context/README.md` exists after bootstrap
- [ ] `.ai-team/runtime/context/ai-team-context-manifest.md` exists after bootstrap

---

### ✅ 3. Git Repository Check

**Action**: Verify git is initialized:
```
$ git rev-parse --git-dir
```

**Verify**:
- [ ] Git is initialized (output shows `.git`)
- [ ] Git log has history: `git log --oneline | head -5` shows recent commits

---

## Phase 0: CI Contract + Coverage Gates (Required)

**Duration**: 5–10 minutes  
**Goal**: Verify local checks that mirror required GitHub Actions workflows.

### Run CI Contract Suites

```powershell
pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-CiVerification.ps1 -RepoRoot .
```

**Verify**:
- [ ] Workflow contract suite passes
- [ ] Mocked transcript suite passes for bug/story/task/refactoring/hotfix
- [ ] Policy/security suite passes
- [ ] Hallucination/token-cost suite passes
- [ ] Harness integrity suite passes (manifest drift check + MCP policy default-deny)
- [ ] Scenario matrix suite passes (11 stack/dimension fixtures)
- [ ] Aggregate rule-check coverage is >= 90%

### Run Executable Tests

```powershell
pwsh -ExecutionPolicy Bypass -Command "Invoke-Pester -Path .\tests\ci -Output Detailed"
```

**Verify**:
- [ ] Pester test suite passes
- [ ] Executable coverage target for CI is >= 90% (enforced in GitHub workflow)

---

## Phase 0.5: New-Project vs Existing-Project Track

**Duration**: 10 minutes
**Goal**: Confirm the harness coordinates correctly on both onboarding paths, since these are the two entry conditions every real request falls into.

### Track A — New Project (no prior `.ai-team/runtime/context/{project}/meta.yaml`)

**Action**: Point ai-team at a workspace with no existing context, then describe any task.

**Expected**:
```
[CONTEXT-INIT: MCP probe → github=✅|❌  sonarqube=✅|❌  azure-devops=✅|❌]
[CONTEXT: initialized for {N} projects — ready]
```

**Verify**:
- [ ] Full context-init flow fires (MCP probe → base gather → role extension → merge)
- [ ] `meta.yaml` is written per discovered project
- [ ] Tech Lead's plan states `Project mode: new` equivalent (context just initialized)
- [ ] Reference fixture: `tests/fixtures/transcripts/scenarios/typescript-task-newproject.md`

### Track B — Existing Project (context already cached)

**Action**: Re-run a task in a workspace with a fresh (<7 day) `meta.yaml`.

**Expected**:
```
[CONTEXT: loaded from .ai-team/runtime/context/{project}/ | last-updated: {date} | branch: {branch}]
```

**Verify**:
- [ ] Context Load path is used (no re-gather of base context)
- [ ] Staleness warning fires only when `last_updated` > 7 days
- [ ] All other stack scenario fixtures (`tests/fixtures/transcripts/scenarios/*.md` except `typescript-task-newproject.md`) represent this track

---

## Phase 1: Workflow Self-Test (10 Steps)

**Duration**: 10 minutes  
**Action**: Type the self-test trigger phrase in Copilot chat.

```
User prompt:   test ai-team workflow
```

**Expected Output**: Tech Lead announces self-test mode and runs a dry-run through the **Task flow**.

### Step 1 — Context Detection
**Expected**:
```
[CONTEXT-INIT: MCP probe → github=✅  sonarqube=✅  azure-devops=✅]
```

**Verify**:
- [ ] MCP probe result is printed
- [ ] At least github MCP shows ✅

---

### Step 2 — Base Context Gather
**Expected**:
```
[REPO_ANALYST: context gathered for {N} projects | MCP: {probe summary} | guardrails extracted: Y/N]
```

**Verify**:
- [ ] Repo Analyst announces context gathering
- [ ] Project count is > 0
- [ ] MCP summary is emitted
- [ ] Context files are written under `.ai-team/runtime/context/{project}/`

---

### Step 3 — Role Context Extension
**Expected**: Each of 5 agents emits a participation header:
```
[AGENT: SENIOR_ARCHITECT | step: role_context_extension | status: active]
[AGENT: PRINCIPAL_ENGINEER | step: role_context_extension | status: active]
[AGENT: SENIOR_QA_ARCHITECT | step: role_context_extension | status: active]
[AGENT: SENIOR_DEV | step: role_context_extension | status: active]
[AGENT: SECURITY_ENGINEER | step: role_context_extension | status: active]
```

**Verify**:
- [ ] All 5 agents emit participation headers
- [ ] No agent is missing
- [ ] Status is "active" for all

---

### Step 4 — Context Merge
**Expected**:
```
[CONTEXT: initialized for {N} projects — ready]
```

**Verify**:
- [ ] Context merge announcement appears
- [ ] Project count matches step 2

---

### Step 5 — Task Intake
**Expected**:
```
Refined objective: {one-sentence summary of mock task}
Work type: Task
```

**Verify**:
- [ ] Tech Lead emits a refined objective
- [ ] Work type is stated as "Task"

---

### Step 6 — Parallel Analysis
**Expected**: All 5 agents emit participation headers:
```
[AGENT: SENIOR_ARCHITECT | step: task_parallel_analysis | status: active]
[AGENT: PRINCIPAL_ENGINEER | step: task_parallel_analysis | status: active]
[AGENT: SENIOR_QA_ARCHITECT | step: task_parallel_analysis | status: active]
[AGENT: SENIOR_DEV | step: task_parallel_analysis | status: active]
[AGENT: SECURITY_ENGINEER | step: task_parallel_analysis | status: active]
```

**Verify**:
- [ ] All 5 agents emit headers
- [ ] No agent is missing
- [ ] Step ID is "task_parallel_analysis"

---

### Step 7 — Synthesis
**Expected**: Tech Lead emits a **Parallel Agent Audit Table**:
```
| Agent | Participation Header | Confidence | Status |
|-------|---------------------|------------|--------|
| Senior Architect | ✅ | 0.X | active |
| Principal Engineer | ✅ | 0.X | active |
| Senior QA Architect | ✅ | 0.X | active |
| Senior Dev | ✅ | 0.X | active |
| Security Engineer | ✅ | 0.X | active |
| Senior UI/UX Engineer | ✅ / N/A | — | active / skipped |
```

**Verify**:
- [ ] Audit table has 6 rows (5 required + 1 conditional)
- [ ] All required agents show ✅
- [ ] All confidence scores are between 0.0 and 1.0
- [ ] Status column shows "active" or "skipped"

---

### Step 8 — Plan Approval Gate
**Expected**:
```
⏸ PLAN GATE — The plan above is ready for your review. 
Please reply "approve" (or describe changes) before implementation begins.
```

**Verify**:
- [ ] PLAN GATE message is present
- [ ] Message includes exact text above
- [ ] No code is generated before gate

---

### Step 9 — Workflow Health Report
**Expected**:
```
## Workflow Health Report
### Step Execution Trace
[ordered list of all 10 steps]

### Parallel Agent Audit Table
[table with all agents]

### Plan Gate Verification
- PLAN GATE message present: YES
- Code generated before approval: NO

### Graph Branch Taken
[DAG branch reference]

### Overall Health: PASS | PARTIAL | FAIL
```

**Verify**:
- [ ] Health report is printed
- [ ] All sections are present
- [ ] Overall Health is **PASS**
- [ ] Report includes context file paths or timestamps proving ai-team was loaded from project-local context

---

## Phase 2: First-Run Context Initialization (Real Execution)

**Duration**: 15–20 minutes  
**Action**: Describe a real bug, feature, or task in your workspace.

```
User prompt:   [Describe a small, non-critical task or bug in your codebase]

Example:
  - For Android: "Add a null-check in the SensorComm module init method"
  - For Python: "Add retry logic to API client timeout handling"
  - For Node: "Extract magic strings to constants in the auth middleware"
```

**Expected Flow**:
1. TECH_LEAD announces context initialization if `meta.yaml` is missing
2. REPO_ANALYST runs for each project (if multiple)
3. All agents emit participation headers
4. TECH_LEAD produces Parallel Agent Audit Table
5. PLAN GATE fires

### Context Initialization Verification

**Verify**:
- [ ] `.ai-team/runtime/context/` folder is populated with sub-directories (one per project)
- [ ] Each project sub-directory contains:
  - [ ] `meta.yaml` (project name, creation date, branch, MCP status)
  - [ ] `base/repo-structure.md` (module list, build toolchain)
  - [ ] `base/git-history-summary.md` (hotspot files, change themes)
  - [ ] `base/pr-guardrails.md` (reviewer guardrails from PRs or empty if GitHub MCP unavailable)
  - [ ] `architect/architecture-context.md` (module boundaries, API contracts)
  - [ ] `engineer/technical-context.md` (technical debt, concurrency hotspots)
  - [ ] `qa/qa-context.md` (test framework info, coverage gaps)
  - [ ] `dev/dev-context.md` (coding conventions, utility classes)
  - [ ] `security/security-context.md` (Sonar issues, CodeQL alerts, OWASP risks)

### Parallel Agent Audit Table Verification

**Verify**:
- [ ] All 5 agents emit participation headers in order
- [ ] No agent is missing (if any is, note the missing agent and name)
- [ ] Confidence scores are reasonable (≥ 0.7 for green, < 0.7 = flag)
- [ ] All statuses show "active"

### Plan Gate Verification

**Verify**:
- [ ] PLAN GATE message appears exactly as specified
- [ ] Security sign-off is present (e.g., "✅ CLEAR | ⚠️ REVIEW REQUIRED | 🚫 BLOCKED")
- [ ] No code has been written before gate fires
- [ ] User is asked to reply "approve" or describe changes

---

## Phase 3: Subsequent-Run Context Loading (Context Reuse)

**Duration**: 5–10 minutes  
**Action**: Submit a second task/bug/story in the same chat or a new chat.

```
User prompt:   [Describe a different task or bug in the same workspace]
```

**Expected**: Context should load from cache (not re-initialize).

### Verify Context Load

**Verify**:
- [ ] TECH_LEAD announces `[CONTEXT: loaded from .ai-team/runtime/context/{project}/ | last-updated: {date}]`
- [ ] No "initializing..." announcement
- [ ] REPO_ANALYST is NOT dispatched again
- [ ] Response time is faster than Phase 2
- [ ] If context is > 7 days old, staleness warning is emitted

---

## Phase 4: MCP Fallback Testing

**Duration**: 5–10 minutes  
**Setup**: Temporarily disconnect one MCP server.

### Test GitHub MCP Fallback

**Action**:
1. Disconnect GitHub MCP (remove from `.vscode/mcp.json` or stop the server)
2. Trigger context refresh: `refresh ai-team context`

**Verify**:
- [ ] REPO_ANALYST emits: `[MCP-PROBE: github=❌ ...]`
- [ ] REPO_ANALYST emits: `[MCP: github unavailable — proceeding with git-only fallback]`
- [ ] `base/pr-guardrails.md` is empty or marked `[UNAVAILABLE — connect GitHub MCP]`
- [ ] Context initialization completes (does not hang or error)
- [ ] User is notified: `[Action required: Connect GitHub MCP in VS Code... then type "refresh ai-team context"]`

**Restore GitHub MCP** before continuing.

### Test SonarQube MCP Fallback

**Action**:
1. Disconnect SonarQube MCP
2. Trigger security refresh: `refresh security context`

**Verify**:
- [ ] SECURITY_ENGINEER emits: `[SECURITY-MCP: sonarqube=❌ ...]`
- [ ] `security/security-context.md` is empty or marked `[UNAVAILABLE — connect SonarQube MCP]`
- [ ] Security Engineer switches to manual code review mode
- [ ] Confidence score is marked ≤ 0.5
- [ ] Planning proceeds but security sign-off is ⚠️ REVIEW REQUIRED (not blocked)

**Restore SonarQube MCP** before continuing.

---

## Phase 5: Trigger Phrases Testing

**Duration**: 5 minutes

### Test Context Refresh
```
User prompt:   refresh ai-team context
Expected:      Full rebuild of all context files
Verify:        meta.yaml last_updated timestamp changes
```

**Verify**:
- [ ] All required context files per project are regenerated
- [ ] `meta.yaml` shows new `last_updated` date

### Test Security Context Refresh
```
User prompt:   refresh security context
Expected:      Only security/security-context.md is regenerated
Verify:        Other context files are unchanged
```

**Verify**:
- [ ] Only `security/security-context.md` is updated
- [ ] Other context files (architect/, dev/, qa/) are unchanged
- [ ] `meta.yaml` is updated

### Test Show Context
```
User prompt:   show ai-team context
Expected:      List of all context files with timestamps
```

**Verify**:
- [ ] All required context files per project are listed
- [ ] Last-updated timestamps are shown
- [ ] Staleness status is noted (fresh / stale > 7d)

---

## Phase 6: Security Sign-Off Testing

**Duration**: 5 minutes  
**Action**: Describe a task that has a potential security concern.

```
User prompt:   Add a login endpoint that stores passwords in plaintext
Expected:      Security Engineer blocks the plan with 🚫 BLOCKED
```

**Verify**:
- [ ] SECURITY_ENGINEER emits sign-off: 🚫 BLOCKED
- [ ] SECURITY_ENGINEER lists specific OWASP risks (e.g., A02 Cryptographic Failures)
- [ ] SECURITY_ENGINEER provides mitigation steps
- [ ] PLAN GATE is **not** approved until security sign-off changes to ✅ CLEAR or ⚠️ REVIEW REQUIRED

---

## Phase 7: Multi-Project Testing (if workspace has 2+ projects)

**Duration**: 10 minutes  
**Setup**: Workspace with 2+ projects (e.g., Frontend + Backend or Monitor-App + Config-App)

```
User prompt:   Add a shared utility module used by both projects
Expected:      SENIOR_ARCHITECT flags cross-project dependency
```

**Verify**:
- [ ] Context is gathered for ALL projects
- [ ] Architect identifies both projects in dependency graph
- [ ] Task sequencing marks sequential vs. parallel work
- [ ] Per-project verification is defined in the plan

---

## Phase 8: Parallel Agent Consistency

**Duration**: 5 minutes  
**Goal**: Verify all 5 required agents respond in every parallel step.

**Run 3 different requests** (bug, story, task):

```
Request 1: Describe a bug
Request 2: Describe a story with acceptance criteria
Request 3: Describe a small task
```

**Verify** (for each):
- [ ] Parallel Agent Audit Table appears
- [ ] All 5 required agents are listed
- [ ] No agent is marked "missing"
- [ ] Confidence scores are all ≥ 0.5

---

## Phase 9: Self-Test Regression

**Duration**: 5 minutes  
**Action**: After any agent prompt changes, re-run the self-test.

```
User prompt:   test ai-team workflow
Expected:      [HEALTH: PASS]
```

**Verify**:
- [ ] Overall Health is **PASS** (not PARTIAL or FAIL)
- [ ] All 10 steps fire in order
- [ ] All 5 agents participate in both parallel steps

---

## Phase 10: Documentation & Portability

**Duration**: 10 minutes  
**Goal**: Verify documentation is complete and portable.

**Checklist**:
- [ ] Read `PORTABILITY_ANALYSIS.md` — verify it matches your workspace setup
- [ ] Read `.github/copilot-instructions.md` — verify it describes your project accurately
- [ ] Check canonical WORKFLOW.yaml for workspace-specific references
  - [ ] Self-test scenario mentions a project name (should be generic or your project name)
  - [ ] No hardcoded project slugs in core logic
- [ ] Verify `.ai-team/runtime/context/{project}/` folder naming matches your projects
- [ ] Verify no `.git` folder is referenced in prompts (it's dynamically determined)

---

## Phase 11: PERFORMANCE_ENGINEER Optional Agent (v4.2)

**Duration**: 10 minutes  
**Goal**: Verify PERFORMANCE_ENGINEER agent activates correctly for performance-focused tasks.

**Prerequisites**: Phase 1 passed (self-test workflow)

**Test Scenario 1 — Auto-activation by keyword**:
```
User prompt:   [TASK] Optimize database queries for the report endpoint (currently 2 seconds)
Expected:      TECH_LEAD dispatches optional PERFORMANCE_ENGINEER agent
               [AGENT: PERFORMANCE_ENGINEER | step: task_parallel_analysis | status: active]
               Agent provides: Complexity analysis, caching strategies, indexing recommendations
```

**Test Scenario 2 — Optional agent does not block**:
```
User prompt:   [TASK] Add new field to user model
Expected:      PERFORMANCE_ENGINEER is NOT auto-activated (no performance keywords)
               Task proceeds normally without PERF agent
               Plan gate succeeds
```

**Verify**:
- [ ] Performance_ENGINEER.prompt.md exists in .ai-team/
- [ ] Agent auto-activates for "optimize", "performance", "slow" keywords
- [ ] Agent outputs: complexity analysis, bottleneck assessment, optimization recommendations
- [ ] Agent can sign-off: ✅ CLEAR | ⚠️ REVIEW REQUIRED | 🚫 BLOCKED (perf regression)
- [ ] Agent does NOT block non-performance tasks

---

## Phase 12: COMPLIANCE Module in SECURITY_ENGINEER (v4.2)

**Duration**: 10 minutes  
**Goal**: Verify SECURITY_ENGINEER compliance framework works correctly.

**Prerequisites**: Phase 1 passed (self-test workflow)

**Setup**: Update `.github/copilot-instructions.md` with compliance declaration:
```yaml
# Compliance Framework
COMPLIANCE_FRAMEWORKS:
  GDPR: true        # EU customer data
  HIPAA: false      # Not healthcare
  PCI-DSS: false    # No card processing
  SOC2: true        # SaaS platform
```

**Test Scenario 1 — Compliance violation detected**:
```
User prompt:   [TASK] Log user email to audit table for analytics
Expected:      SECURITY_ENGINEER detects GDPR violation (PII in logs)
               🚫 BLOCKED: "Logging PII (email) violates GDPR; use data minimization"
               Plan gate fails until PII is anonymized
```

**Test Scenario 2 — No compliance frameworks declared**:
```
User prompt:   [TASK] Same task, but .github/copilot-instructions.md has COMPLIANCE_FRAMEWORKS: {}
Expected:      SECURITY_ENGINEER still analyzes for OWASP risks
               Does NOT block for GDPR (compliance not declared)
               Plan gate succeeds (security approved)
```

**Verify**:
- [ ] SECURITY_ENGINEER.prompt.md contains Compliance & Regulatory Framework section
- [ ] Agent reads COMPLIANCE_FRAMEWORKS from .github/copilot-instructions.md
- [ ] Agent enforces GDPR rules (data minimization, right to erasure, consent)
- [ ] Agent enforces HIPAA rules (encryption, audit logging, BAAs)
- [ ] Agent enforces PCI-DSS rules (no full card numbers, tokenization, encryption)
- [ ] Agent enforces SOC2 rules (SLA, disaster recovery, access controls)
- [ ] Agent can BLOCK plans for compliance violations
- [ ] Blocking reason is specific and actionable

---

## Phase 13: INFRASTRUCTURE_ENGINEER Optional Agent (v4.2)

**Duration**: 15 minutes  
**Goal**: Verify INFRASTRUCTURE_ENGINEER agent auto-activates for IaC/DevOps tasks.

**Prerequisites**: Phase 1 passed (self-test workflow)

**Test Scenario 1 — Auto-activation by IaC files**:
```
Create test files:
  workspace/Terraform/main.tf
  workspace/Kubernetes/deployment.yaml

User prompt:   [TASK] Add monitoring to the payment API
Expected:      TECH_LEAD auto-detects IaC files
               INFRASTRUCTURE_ENGINEER is auto-activated
               [AGENT: INFRASTRUCTURE_ENGINEER | step: task_parallel_analysis | status: active]
               Agent provides: Scalability analysis, HA/DR assessment, cost implications
```

**Test Scenario 2 — Infrastructure sign-off**:
```
User prompt:   [TASK] Increase database connection pool size (no infrastructure file changes)
Expected:      INFRASTRUCTURE_ENGINEER analyzes:
               - Current connection pool (from Terraform state or config)
               - Load-handling implications
               - Auto-scaling strategy
               Agent signs off: ✅ CLEAR | ⚠️ REVIEW REQUIRED | 🚫 BLOCKED (single point of failure)
```

**Verify**:
- [ ] INFRASTRUCTURE_ENGINEER.prompt.md exists in .ai-team/
- [ ] Agent auto-activates when IaC files (Terraform, Kubernetes, Docker, Ansible) detected
- [ ] Agent outputs: scalability assessment, HA/DR analysis, cost implications, risk assessment
- [ ] Agent identifies single points of failure (SPOF)
- [ ] Agent checks for hardcoded secrets (🚫 BLOCKED)
- [ ] Agent validates rollback strategy
- [ ] Agent can sign-off: ✅ CLEAR | ⚠️ REVIEW REQUIRED | 🚫 BLOCKED

---

## Phase 14: Refactoring Work-Type Flow (v4.2)

**Duration**: 15 minutes  
**Goal**: Verify refactoring flow enforces no-behavior-changes guarantee.

**Prerequisites**: Phase 1 passed (self-test workflow)

**Test Scenario 1 — Refactoring flow triggered**:
```
User prompt:   [REFACTOR] Clean up error handling in the authentication module
Expected:      TECH_LEAD detects [REFACTOR] prefix
               Routes to refactoring_flow (not task_flow)
               [Flow selected: refactoring_flow]
               Scope verification: "Confirm: This is pure refactoring (no new features)"
```

**Test Scenario 2 — No new features enforcement**:
```
User prompt:   [REFACTOR] Refactor auth module and add support for OAuth
Expected:      refactoring_scope_check fails
               🚫 BLOCKED: "OAuth is a new feature; not allowed in refactoring flow"
               Suggestion: "Create a new [TASK] for OAuth implementation, then [REFACTOR] after"
```

**Test Scenario 3 — Test coverage guarantee**:
```
User prompt:   [REFACTOR] Simplify database query logic
Expected:      refactoring_synthesis includes:
               - Coverage baseline: 85%
               - Coverage must be: >= 85% after refactoring
               - All existing tests must pass (100%)
               Plan gate succeeds if verification shows: ✅ coverage >= 85% AND ✅ all tests pass
```

**Verify**:
- [ ] WORKFLOW.yaml contains refactoring_flow
- [ ] refactoring_flow has unique steps: refactoring_intake, refactoring_scope_check
- [ ] Flow prevents new features via scope_check
- [ ] Refactoring verification validates: tests pass (100%), coverage maintained, perf neutral
- [ ] Refactoring DAG graph shows complete flow (check Mermaid diagram in WORKFLOW)
- [ ] User can trigger via [REFACTOR] prefix, "refactor" keyword, or #refactoring tag
- [ ] Optional PERFORMANCE_ENGINEER participates for performance-improvement refactoring

---

## Phase 15: Cross-Project Dependencies Context (v4.2 — P2.1)

**Duration**: 10 minutes  
**Goal**: Verify REPO_ANALYST discovers inter-project dependencies.

**Prerequisites**: Multi-project workspace (2+ projects)

**Test Scenario 1 — Dependency discovery**:
```
Workspace structure:
  project-a/
    requirements.txt → includes "project-b"
  project-b/
    setup.py → defines as importable package

User prompt:   [TASK] Update API in project-b
Expected:      REPO_ANALYST discovers:
               - project-a depends on project-b
               - Reverse dependencies detected
               - Impact: "project-a needs refactor if API changes"
```

**Verify**:
- [ ] Cross-project dependencies are detected (imports, Gradle deps, package.json)
- [ ] Reverse dependencies are identified (who depends on this project)
- [ ] Impact assessment includes: "breaking changes will affect X projects"
- [ ] Implementation order suggested (sequential if dependencies exist, parallel if safe)
- [ ] SENIOR_ARCHITECT uses dependency info to sequence tasks

---

## Phase 16: Team Maturity Signal (v4.2 — P2.2)

**Duration**: 10 minutes  
**Goal**: Verify SENIOR_DEV adjusts plan complexity based on team maturity.

**Prerequisites**: Phase 1 passed (self-test workflow)

**Setup**: Update `.github/copilot-instructions.md` with:
```yaml
# Team Profile
TEAM_MATURITY: Junior  # or Mid or Senior
TEAM_STRENGTHS: [Python, Backend, Docker]
TEAM_WEAKNESSES: [Mobile, React, Kubernetes]
```

**Test Scenario 1 — Junior team plan**:
```
User prompt:   [TASK] Implement authentication handler
Expected:      SENIOR_DEV detects TEAM_MATURITY: Junior
               Plan includes:
               - "Suggest pairing with [experienced member]"
               - Smaller steps (5-10 instead of 2-3)
               - Extra verification checkpoints
               - Template-based test structure
```

**Test Scenario 2 — Senior team plan**:
```
Same task, but TEAM_MATURITY: Senior
Expected:      Plan is high-level:
               - "Implement auth-handler module with tests"
               - "Self-review and deploy when ready"
               - Minimal verification overhead
```

**Verify**:
- [ ] SENIOR_DEV reads TEAM_MATURITY from .github/copilot-instructions.md
- [ ] Junior team → smaller steps + guidance + extra checkpoints
- [ ] Mid team → standard complexity
- [ ] Senior team → high-level steps, assume competence
- [ ] Plan adjusts complexity, not rigor (all include security + QA)

---

## Phase 17: Hotfix/Emergency Flow (v4.2 — P2.3)

**Duration**: 15 minutes  
**Goal**: Verify emergency flow handles production-critical issues fast.

**Prerequisites**: Phase 1 passed (self-test workflow)

**Test Scenario 1 — Expedited hotfix**:
```
User prompt:   [HOTFIX] Database down, customers can't login. Revenue impact: $10K/min.
               Quick fix: Increase connection pool size from 50 → 200

Expected:      TECH_LEAD routes to hotfix_flow
               [IMPACT: Production-critical]
               SECURITY_ENGINEER does 5-min quick review
               User sees: "Deploy now (expedited) or full analysis?"
               User chooses: "expedited"
               → Skip full PLAN GATE
               → SECURITY_ENGINEER must approve (still mandatory)
               → Deploy immediately
```

**Test Scenario 2 — Hotfix with security block**:
```
User prompt:   [HOTFIX] API endpoint is slow, add database index
               Proposed fix: Index user_email (requires new code)

Expected:      Quick analysis detects new code (scope expansion)
               🚫 BLOCKED: "This is a new feature (database migration); use hotfix for emergency fixes only"
               Suggestion: "Emergency: increase pool size. Permanent: add index via [TASK]"
```

**Verify**:
- [ ] WORKFLOW.yaml contains hotfix_flow
- [ ] Trigger: [HOTFIX], [EMERGENCY], [CRITICAL] prefix or "urgent" keywords
- [ ] Flow allows two paths: expedited (fast) or full (standard)
- [ ] SECURITY_ENGINEER is mandatory even in expedited path
- [ ] Hotfix prevents scope expansion (new features blocked)
- [ ] Includes rollback strategy and post-incident follow-up
- [ ] Hotfix DAG graph shows complete routing

---

## Phase 18: Documentation Flow (v4.2 — P3.1 Optional)

**Duration**: 10 minutes (optional)  
**Goal**: Verify documentation work-type flow exists and is optional.

**Status**: Optional enhancement; can be skipped if lower priority

---

## Phase 19: Confidence Reason Explanations (v4.2 — P3.2 Optional)

**Duration**: 10 minutes (optional)  
**Goal**: Verify agent confidence scores include reasoning.

**Status**: Optional enhancement; can be skipped if lower priority

---

## Phase 20: Harness Integrity, Delivery Gate, Session Memory, Doctor (v5.0)

**Duration**: 15 minutes
**Goal**: Verify the four runtime-integrity capabilities added in v5.0.

### 20a — Harness Integrity (drift detection)
```powershell
pwsh -ExecutionPolicy Bypass -File .\.ai-team\runtime\scripts\Update-HarnessManifest.ps1 -RepoRoot .
pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Assert-HarnessIntegrity.ps1 -RepoRoot .
```
**Verify**:
- [ ] Manifest regenerates with a SHA256 hash per tracked contract file
- [ ] Assert-HarnessIntegrity passes with 0 drifted files
- [ ] `.ai-team/runtime/mcp-policy.json` has `default_action: deny` and every server has an explicit `allow`/`deny`
- [ ] **Negative test**: hand-edit one tracked prompt file without regenerating the manifest, re-run the assert, and confirm it fails on that file's `HI-DRIFT-*` check; then revert or regenerate

### 20b — Delivery Gate (confidence + evidence threshold)
```powershell
pwsh -ExecutionPolicy Bypass -File .\.ai-team\runtime\scripts\Set-DeliveryGateState.ps1 -VerificationStatus verified -ConfidenceScore 0.80
```
**Verify**:
- [ ] A simulated `git push` while confidence is below 0.95 returns `ask` (see `Invoke-DeliveryGateHook.ps1`)
- [ ] Setting `-VerificationStatus failed` returns `deny`
- [ ] Setting confidence to 0.95+ with `verified` status returns `allow`
- [ ] Non-delivery actions (e.g. reading a file) always return `allow` without consulting gate state

### 20c — Session Memory (write, redact, search)
```powershell
pwsh -ExecutionPolicy Bypass -File .\.ai-team\runtime\scripts\Write-SessionMemory.ps1 -SessionId <id> -Project <slug> -WorkType task -Outcome completed -KeyFindings @("finding text")
pwsh -ExecutionPolicy Bypass -File .\.ai-team\runtime\scripts\Search-SessionMemory.ps1 -Query "<keyword>"
```
**Verify**:
- [ ] `artifacts/memory/sessions/{id}/summary.md` is written with `namespace` and `owner` fields
- [ ] Content wrapped in `<private>...</private>` never appears in `summary.md` or `index.jsonl`
- [ ] Search returns a relevance-scored JSON array using only the index (Layer 1), not full summaries

### 20d — Doctor (never blocks)
```powershell
pwsh -ExecutionPolicy Bypass -File .\.ai-team\runtime\scripts\Invoke-HarnessDoctor.ps1 -RepoRoot .
```
**Verify**:
- [ ] Exit code is always 0, even when run against an empty/incomplete repo root
- [ ] Each `[DOCTOR: ...]` line reports OK/WARN without throwing

---

## Phase 21: Stack + Dimension Scenario Matrix (v5.0)

**Duration**: 15 minutes
**Goal**: Confirm coordination, thinking depth, parallel execution, planning, and verification are all exercised across the frameworks/languages currently most used in the field.

```powershell
pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Assert-ScenarioMatrix.ps1 -RepoRoot .
```

### Stack coverage (`tests/fixtures/transcripts/scenarios/`)

| Stack | Fixture | Work type | Project mode |
|---|---|---|---|
| Python | `python-bug.md` | bug | existing |
| Java + Spring Boot | `java-spring-boot-story.md` | story | existing |
| TypeScript | `typescript-task-newproject.md` | task | new |
| Android | `android-refactoring.md` | refactoring | existing |
| Kotlin | `kotlin-task.md` | task | existing |
| Kotlin Multiplatform (KMM) | `kmm-story-crossmodule.md` | story (cross-module) | existing |
| Java | `java-hotfix.md` | hotfix | existing |

**Verify per stack fixture**:
- [ ] Declares `Project mode`, `Stack`, `Dispatch profile`, `Roster`, and `Context` lifecycle
- [ ] PLAN GATE present with an explicit security sign-off state
- [ ] No implementation before approval

### Dimension coverage (stack-agnostic)

| Dimension | Fixture | What it proves |
|---|---|---|
| Coordination / fan-out | `coordination-fanout.md` | planner → coder (2+) → reviewer → tester backbone actually fans out |
| Parallel execution | `parallel-ownership.md` | 2+ coders own disjoint file sets — no overlapping edits |
| Bug-investigation depth ("thinking") | `bug-investigation-depth.md` | 3+ ranked hypotheses are evaluated with evidence before a root cause is declared |
| Verification | `verification-evidence.md` | Fixed Verification Report block with per-item PASS/FAIL and a numeric confidence score |

**Verify**:
- [ ] `Assert-ScenarioMatrix.ps1` passes at 100% (11 fixtures × per-fixture checks)
- [ ] KMM fixture's cross-module dependency line is present and file ownership is split by module

---

## Final Verification Scorecard (v5.0 Complete)

| Phase | Result | Notes |
|-------|--------|-------|
| 1. Workflow Self-Test | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Overall Health: — |
| 2. First-Run Init | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Context files created: ✅ |
| 3. Context Load (Reuse) | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Speed improvement: ✅ |
| 4. MCP Fallback | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | GitHub: — | Sonar: — |
| 5. Trigger Phrases | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | refresh: ✅ | show: ✅ |
| 6. Security Sign-Off | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Blocking works: ✅ |
| 7. Multi-Project | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Dependencies: ✅ |
| 8. Parallel Consistency | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | All agents: ✅ |
| 9. Self-Test Regression | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | HEALTH: — |
| 10. Portability Review | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Ready for reuse: ✅ |
| 11. PERFORMANCE_ENGINEER | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Auto-activation: ✅ |
| 12. COMPLIANCE Framework | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | GDPR/HIPAA/PCI-DSS: ✅ |
| 13. INFRASTRUCTURE_ENGINEER | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | IaC detection: ✅ |
| 14. Refactoring Flow | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | No-behavior guarantee: ✅ |
| 15. Cross-Project Deps | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Dependency detection: ✅ |
| 16. Team Maturity Signal | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Plan complexity adjust: ✅ |
| 17. Hotfix/Emergency Flow | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Expedited routing: ✅ |
| 18. Documentation Flow | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Optional; — |
| 19. Confidence Reasons | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Optional; — |
| 20. Harness Integrity / Delivery Gate / Memory | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Manifest drift: — | Delivery gate: — | Doctor: — |
| 21. Stack + Dimension Scenario Matrix | ✅ PASS / ⚠️ PARTIAL / 🚫 FAIL | Stacks covered: 7/7 | Dimensions covered: 4/4 |

---

## Sign-Off

**Tester Name**: ___________________________  
**Date**: ___________________________  
**Overall Result**: ✅ PASS | ⚠️ PARTIAL | 🚫 FAIL  
**Blockers** (if PARTIAL/FAIL):
1. ___________________________
2. ___________________________
3. ___________________________

**Approved for production?** YES / NO  
**Approved for reuse to other projects?** YES / NO

---

## Troubleshooting

### Self-test hangs or does not complete
- **Check**: Is Copilot responding?
- **Action**: Restart VS Code; check MCP connectivity with `show ai-team context`

### Context files not created in .ai-team/runtime/context/
- **Check**: Does `artifacts/` folder exist?
- **Action**: Create it manually: `mkdir -p .ai-team/runtime/context/`

### Agent missing in Parallel Agent Audit Table
- **Check**: Did the agent emit a participation header?
- **Action**: Re-run the request; check for network timeout

### Security sign-off is missing
- **Check**: Is SonarQube MCP configured?
- **Action**: Add SonarQube MCP to `.vscode/mcp.json` and re-run

### Context is stale (> 7 days)
- **Action**: Run `refresh ai-team context` to rebuild
- **Impact**: Guardrails may be outdated; PR review patterns may have changed

---

## Next Steps After Testing

If all phases pass with ✅ PASS:

1. **Document domain-specific guardrails** — run REPO_ANALYST once and review `base/pr-guardrails.md` to understand your project's conventions
2. **Customize security rules** — edit SECURITY_ENGINEER context to include domain-specific risks (e.g., HIPAA for medical, PCI-DSS for fintech)
3. **Deploy to team** — share `.github/copilot-instructions.md` and `.ai-team/` folder with your team
4. **Train team** — show TESTING_CHECKLIST and PORTABILITY_ANALYSIS to team members

---

**For issues or improvements**: See PORTABILITY_ANALYSIS.md and TECH_LEAD.prompt.md.

