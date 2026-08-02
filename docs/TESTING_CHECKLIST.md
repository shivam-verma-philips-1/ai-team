# AI Team Testing Checklist — v3.0

**Purpose**: Verify all ai-team components work correctly before deploying to production or new projects.  
**Estimated Time**: 30–45 minutes  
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
  ai-team/
    TECH_LEAD.prompt.md                 ← MUST exist
    REPO_ANALYST.prompt.md              ← MUST exist
    SECURITY_ENGINEER.prompt.md         ← MUST exist
    SENIOR_ARCHITECT.prompt.md          ← MUST exist
    PRINCIPAL_ENGINEER.prompt.md        ← MUST exist
    SENIOR_QA_ARCHITECT.prompt.md       ← MUST exist
    SENIOR_DEV.prompt.md                ← MUST exist
    SENIOR_UI_UX_ENGINEER.prompt.md     ← MUST exist
    WORKFLOW.github-copilot.yaml        ← MUST exist
  artifacts/context/                    ← CREATE if missing
```

**Verify**:
- [ ] All 8 agent prompt files exist in `ai-team/`
- [ ] `.github/copilot-instructions.md` exists
- [ ] `artifacts/context/` folder exists (create if missing)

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

## Phase 1: Workflow Self-Test (9 Steps)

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
[ordered list of all 9 steps]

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
- [ ] `artifacts/context/` folder is populated with sub-directories (one per project)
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
- [ ] TECH_LEAD announces `[CONTEXT: loaded from artifacts/context/{project}/ | last-updated: {date}]`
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
- [ ] All 8 files per project are regenerated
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
- [ ] All 8 files per project are listed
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
- [ ] All 9 steps fire in order
- [ ] All 5 agents participate in both parallel steps

---

## Phase 10: Documentation & Portability

**Duration**: 10 minutes  
**Goal**: Verify documentation is complete and portable.

**Checklist**:
- [ ] Read `PORTABILITY_ANALYSIS.md` — verify it matches your workspace setup
- [ ] Read `.github/copilot-instructions.md` — verify it describes your project accurately
- [ ] Check WORKFLOW.github-copilot.yaml for workspace-specific references
  - [ ] Self-test scenario mentions a project name (should be generic or your project name)
  - [ ] No hardcoded project slugs in core logic
- [ ] Verify `artifacts/context/{project}/` folder naming matches your projects
- [ ] Verify no `.git` folder is referenced in prompts (it's dynamically determined)

---

## Final Verification Scorecard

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

### Context files not created in artifacts/context/
- **Check**: Does `artifacts/` folder exist?
- **Action**: Create it manually: `mkdir -p artifacts/context/`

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
3. **Deploy to team** — share `.github/copilot-instructions.md` and `ai-team/` folder with your team
4. **Train team** — show TESTING_CHECKLIST and PORTABILITY_ANALYSIS to team members

---

**For issues or improvements**: See PORTABILITY_ANALYSIS.md and TECH_LEAD.prompt.md.
