# AI Team v3.0 → v4.0 — Improvement Plan

> Historical plan log: this file tracks an earlier implementation cycle. Current operational contract is defined by the workflow and prompt files in this repository.

**Branch**: `improve/v3-universal-support`  
**Date Started**: 2026-08-02  
**Baseline Commit**: `de2ca6d` (v3.0 production-ready)  
**Target Completion**: 2026-08-20  
**Status**: 🚀 **P1+P2 COMPLETE** | 7/10 items delivered | Ready for full verification

---

## Overview

Comprehensive improvement plan to enhance ai-team for **universal project support**. This document tracks all 10 improvements across 3 priority levels.

### Summary of Improvements

| Priority | Item | Agent/File | Effort | Impact | Status |
|----------|------|-----------|--------|--------|--------|
| **P1** | PERFORMANCE_ENGINEER | New agent | 2h | High | ✅ COMPLETE |
| **P1** | COMPLIANCE module | SECURITY_ENGINEER.prompt.md | 1h | High | ✅ COMPLETE |
| **P1** | INFRASTRUCTURE_ENGINEER | New agent | 2h | High | ✅ COMPLETE |
| **P1** | Refactoring flow | WORKFLOW.yaml | 2h | High | ✅ COMPLETE |
| **P2** | Cross-project deps | REPO_ANALYST.prompt.md | 2h | Medium | ✅ COMPLETE |
| **P2** | Team maturity signal | SENIOR_DEV.prompt.md | 1h | Medium | ✅ COMPLETE |
| **P2** | Hotfix/emergency flow | WORKFLOW.yaml | 2h | Medium | ✅ COMPLETE |
| **P3** | Documentation flow | WORKFLOW.yaml | 1h | Low | 💡 Optional |
| **P3** | Confidence reasons | TECH_LEAD.prompt.md | 1.5h | Low | 💡 Optional |
| **P3** | Skills matrix | .github/copilot-instructions.md | 1h | Low | 💡 Optional |

**Completion**: P1: 4/4 (100%) | P2: 3/3 (100%) | P3: 0/3 (0%) | **Overall: 7/10 (70%)**  
**Actual Effort**: ~14 hours (P1+P2 completed; ahead of schedule)  
**Next**: Full verification + P3 optional enhancements

---

## Priority 1: Critical Additions (Universal Support)

### 1.1 — PERFORMANCE_ENGINEER Agent ✅ 

**Status**: 🚀 **IN PROGRESS**

**Purpose**: Dedicated performance/optimization analysis  
**Participation**: Optional in Story + Task flows (when performance is critical)  
**Activation**: User mentions "performance", "optimize", "slow", or task tags with `#performance`

**Responsibilities**:
- Analyze algorithmic complexity (Big O analysis)
- Memory usage patterns (heap, GC implications)
- CPU vs I/O tradeoffs
- Caching strategies
- Bottleneck identification
- Query optimization
- Concurrency optimization

**Context Files** (auto-written):
- `performance/performance-context.md` — baseline metrics, known hotspots, perf goals

**Sign-off**:
- ✅ CLEAR — Performance acceptable
- ⚠️ REVIEW REQUIRED — Acceptable but could optimize
- 🚫 BLOCKED — Performance regression detected

**Implementation**:
- Based on PRINCIPAL_ENGINEER template
- Domain focus: algorithmic efficiency, not just correctness
- MCP: Can query SonarQube for complexity metrics
- Fallback: Manual code review for perf concerns

---

### 1.2 — COMPLIANCE Module Enhancement ✅

**Status**: 🔄 **Next (after PERFORMANCE_ENGINEER)**

**File**: `SECURITY_ENGINEER.prompt.md`

**Enhancement**: Add compliance-specific rules section

**New Content**:
```markdown
## Compliance & Regulatory Framework

### GDPR (General Data Protection Regulation)
- Data minimization: Only collect necessary data
- Right to erasure: Support data deletion workflows
- Consent management: Explicit opt-in, not opt-out
- Data residency: Respect regional storage requirements
- DPA (Data Processing Agreement): For third-party integrations
- Breach notification: < 72 hours required

### HIPAA (Health Insurance Portability & Accountability)
- PHI (Protected Health Information) handling
- Encryption at rest + in transit (AES-256, TLS 1.2+)
- Access controls: Role-based, audit logging
- Authentication: MFA required for sensitive data
- Audit trails: Immutable, timestamped logs
- Business Associate Agreements: For vendors

### PCI-DSS (Payment Card Industry Data Security Standard)
- Card data: Never log full PAN (Primary Account Number)
- Tokenization: Use payment tokens, not actual cards
- Encryption: Approved algorithms only (AES-256)
- Secure communication: TLS 1.2+, no SSL
- Access control: Need-to-know basis
- Quarterly penetration testing

### SOC 2 (Service Organization Control)
- Security: Access controls, encryption, threat detection
- Availability: Uptime commitments, disaster recovery
- Processing integrity: Data accuracy, completeness
- Confidentiality: Sensitive data protection
- Privacy: PII handling, consent management

### Industry-Specific
- Financial services: SOC 2, PCI-DSS, GLBA
- Healthcare: HIPAA, HITECH, state-specific laws
- Education: FERPA (Family Educational Rights)
- Government: FedRAMP, FISMA
```

**Activation Logic**:
- Read `.github/copilot-instructions.md` for declared compliance requirements
- If workspace declares `GDPR: Yes` → enforce GDPR rules
- If declares `HIPAA: Yes` → enforce HIPAA rules
- Can **BLOCK** plans that violate compliance

**Example Blocking**:
- 🚫 BLOCKED: "Plaintext password in config file violates HIPAA encryption requirement"
- 🚫 BLOCKED: "No data deletion endpoint; violates GDPR right to erasure"

---

### 1.3 — INFRASTRUCTURE_ENGINEER Agent ✅

**Status**: 📋 **Queued after P1.2**

**Purpose**: Dedicated infrastructure & DevOps analysis  
**Participation**: Optional in Story + Task flows (conditional on IaC/DevOps files)  
**Activation**: Workspace contains `Terraform`, `CloudFormation`, `Kubernetes`, `Docker`, `Ansible`

**Responsibilities**:
- Infrastructure code quality (Terraform linting, YAML validation)
- Scalability analysis (auto-scaling groups, load balancing)
- High availability & disaster recovery (HA/DR implications)
- Cost optimization (resource sizing, reserved instances)
- Security (IAM policies, network policies, secrets management)
- Deployment strategy (blue-green, canary, rolling updates)
- Container orchestration (Kubernetes best practices)

**Context Files**:
- `infrastructure/infrastructure-context.md` — current setup, bottlenecks, upgrade opportunities

**Sign-off**:
- ✅ CLEAR — Infrastructure sound
- ⚠️ REVIEW REQUIRED — Works but needs monitoring
- 🚫 BLOCKED — Critical infrastructure issue (single point of failure, security risk)

**MCP Integration**:
- Can query SonarQube IaC scanning results
- Can check Terraform State for current resources

---

### 1.4 — Refactoring Work-Type Flow ✅

**Status**: 📋 **Queued after P1.3**

**File**: `WORKFLOW.github-copilot.yaml`

**Purpose**: Special flow for code refactoring (not bug fixes, not new features)

**Unique Constraints**:
- No new behavior / features
- All existing tests must pass
- Test coverage must maintain or improve
- Performance must not degrade
- No API changes (internal refactor only)

**Flow Structure**:
```
refactoring_flow:
  1. refactoring_scope_verification
     - Confirm: "This is pure refactoring (no new features)"
     - Confirm: Test coverage plan
     - Agents: SENIOR_ARCHITECT, PRINCIPAL_ENGINEER
  
  2. refactoring_parallel_analysis
     - SENIOR_ARCHITECT: Code structure impact
     - PRINCIPAL_ENGINEER: Technical debt reduction
     - SENIOR_QA_ARCHITECT: Test strategy
     - SENIOR_DEV: Implementation complexity
     - PERFORMANCE_ENGINEER (optional): Perf impact
  
  3. refactoring_plan
     - Required: Before/After code comparison
     - Required: List of tests that must pass
     - Required: Coverage improvement plan
     - Required: Performance impact analysis
  
  4. refactoring_approval_gate
     - PLAN GATE (standard)
     - Security Engineer verification (optional)
  
  5. refactoring_verification
     - Run full test suite
     - Check coverage: before vs after
     - Benchmark performance: before vs after
     - Confirm no API changes
```

**Acceptance Criteria (different from normal tasks)**:
```
✅ Behavior preserved
✅ All tests pass (100%)
✅ Test coverage maintained or improved
✅ Performance unchanged or improved
✅ No public API changes
✅ Code is more maintainable/readable
```

**Activation**:
- User prefix: `[REFACTOR]` or `[REFACTORING]`
- TECH_LEAD detects and routes to refactoring flow

---

## Priority 2: Important Improvements (Robustness)

### 2.1 — Cross-Project Dependencies Context

**Status**: 📋 **Queued after P1.4**

**File**: `REPO_ANALYST.prompt.md` + context extension

**Problem**: Multi-repo workspaces have implicit dependencies (e.g., library change affects 5 projects)

**Solution**: 
1. REPO_ANALYST discovers inter-project dependencies
   - Scan code imports: `from ai_team import ...`, `import shared_utils`
   - Scan package managers: `requirements.txt`, `package.json`, `pom.xml` for internal packages
   - Write: `base/cross-project-dependencies.md` (discovered + reverse-deps)

2. SENIOR_ARCHITECT analyzes impact
   - "Changing API in libA affects libB, appA, appB"
   - Flags: "Sequential implementation required" vs "Parallel safe"

3. Task plan includes
   - List of affected projects
   - Implementation order (if sequential)
   - Cross-project testing requirements

**Output File**:
```markdown
# Cross-Project Dependencies

## This Project's Dependencies
- Uses: shared-utils (v2.1)
- Uses: crypto-lib (v1.5)
- Uses: config-provider (v3.0)

## Reverse Dependencies (Projects That Depend on This)
- monitor-app depends on this
- config-app depends on this (indirect via shared-utils)
- auto-setup depends on this (indirect via crypto-lib)

## Implication for Changes
If you modify this project's API:
- monitor-app: Direct impact (1-2 hours refactor needed)
- config-app: Indirect impact via shared-utils (depends on refactor order)
- auto-setup: Indirect impact (low risk, minimal changes)

## Recommended Implementation Order
1. (This project) - make changes
2. shared-utils - update to support new API (if needed)
3. monitor-app - refactor to use new API
4. config-app - inherit changes via shared-utils
5. auto-setup - verify no breaking changes
```

---

### 2.2 — Team Maturity & Skills Signal

**Status**: 📋 **Queued after P2.1**

**File**: `.github/copilot-instructions.md` template + SENIOR_DEV adjustment

**Enhancement to Template**:
```markdown
## Team Profile

### Maturity Level
- Junior: 0-2 years experience; needs detailed guidance
- Mid: 2-5 years; competent, occasional guidance needed
- Senior: 5+ years; deep expertise; high-level guidance OK

**Team Maturity**: [Junior | Mid | Senior]

### Specializations
List areas team is strong in:
**Strong**: [Kubernetes, Python, CI/CD, React]
**Weak**: [Mobile, C#, Security, DevOps]
**Learning**: [Go, Rust, GraphQL]

### Development Preferences
- Code review: Always | For complex changes | Rarely
- Pair programming: Yes | As needed | No
- TDD: Yes | Sometimes | No
- Documentation: Comprehensive | Basic | Minimal

### Team Skills Matrix
| Technology | Expertise | Members | Notes |
|-----------|-----------|---------|-------|
| Python | ⭐⭐⭐⭐⭐ | Alice, Bob | Production experience |
| Kubernetes | ⭐⭐⭐⭐ | Charlie | Internal trainer |
| C# | ⭐ | Dave | Learning |
| Security | ⭐⭐ | Eve | Certification in progress |
```

**SENIOR_DEV Adjustment**:
- Junior team: Break tasks into smaller steps, more verification points, more pair-programming suggestions
- Mid team: Standard detail level
- Senior team: High-level steps, assume competence, minimal verification overhead

**Example Impact**:
```
Junior team plan:
1. Create new file: auth-handler.py
2. (Pair with team member with Python expertise)
3. Implement basic structure
4. Write unit tests (with template)
5. Code review required
6. Deploy with supervision

Senior team plan:
1. Implement auth-handler module with tests
2. Self-review and deploy when ready
```

---

### 2.3 — Hotfix/Emergency Work-Type Flow

**Status**: 📋 **Queued after P2.2**

**File**: `WORKFLOW.yaml`

**Purpose**: Fast-track for critical production issues

**Problem**: Current system requires full PLAN GATE even for emergency fixes

**Solution**: 
New flow with expedited path:
```
hotfix_flow:
  1. hotfix_emergency_intake
     - Confirm: "This is production-critical"
     - Confirm: Customer impact (revenue loss, data loss, security breach)
     - TECH_LEAD gets explicit impact statement
  
  2. hotfix_quick_analysis (reduced depth, 5 min)
     - SECURITY_ENGINEER: Mandatory (no unsafe fixes)
     - PRINCIPAL_ENGINEER: Optional (deep dive only if needed)
     - Others: Skip (too slow)
  
  3. hotfix_quick_plan
     - Required: What's the minimum fix?
     - Required: Temporary fix vs permanent fix timeline
     - Required: Rollback strategy (in case fix breaks things)
  
  4. User Choice:
     - Option A: [PLAN GATE] (wait for full analysis)
     - Option B: [EXPEDITED] (skip full plan, go fast; still needs security sign-off)
  
  5. hotfix_implementation (fast)
     - Minimal testing (smoke test OK)
     - Minimal documentation (add later)
     - Deploy ASAP
  
  6. hotfix_verification (post-deploy)
     - Run full test suite after deployment
     - Document what happened + why
     - Plan permanent fix
```

**Activation**:
- User prefix: `[HOTFIX]` or `[EMERGENCY]` + impact statement
- Or: Explicit request "Can we skip plan gate and go fast?"

**Security**: SECURITY_ENGINEER always reviews (can't skip security)

**Example**:
```
User: [HOTFIX] Database connection pooling exhausted, customers can't login. Revenue impact: $5K/min.

ai-team: 
[HOTFIX MODE] Emergency flow activated.
[SECURITY: Reviewing potential quick fixes...]
[PLAN] Increase pool size from 50 → 200 (temporary)
[OPTIONS] 
  A) Full PLAN GATE (5 min analysis)
  B) EXPEDITED (deploy now, full analysis later)

User: B (expedited)

ai-team:
✅ SECURITY_ENGINEER approved (safe change)
[Implement] Increase pool size
[Deploy] 2 min deployment
[Verify] Connection pooling stable
[Follow-up] Root cause analysis in normal flow
```

---

## Priority 3: Nice-to-Have Enhancements (DX)

### 3.1 — Documentation Work-Type Flow

**Status**: 💡 **Optional** (lower priority)

**Purpose**: Special flow for pure documentation tasks (README, API docs, wiki)

**Rationale**: Docs have different AC than code (clarity, accuracy, examples)

---

### 3.2 — Confidence Scoring Reasons

**Status**: 💡 **Optional**

**Purpose**: Explain why agent confidence is low

**Example Enhancement**:
```
[AGENT: SENIOR_DEV | confidence: 0.65 | reason: project-new-to-us; patterns unfamiliar | suggestion: pair-programming recommended]
[AGENT: SENIOR_ARCHITECT | confidence: 0.92 | reason: high-precedent; similar work done before; established patterns]
```

---

### 3.3 — Skills Matrix Context

**Status**: 💡 **Optional**

**Purpose**: Make team skills visible in context (extends 2.2)

---

## Implementation Schedule

### Week 1 (Aug 5–9) ✅ COMPLETED (P1.1)
- ✅ PERFORMANCE_ENGINEER.prompt.md (create new agent) — Commit a373443
- ✅ TESTING_CHECKLIST Phase 11 added
- ✅ Commit & validation passed

### Week 2 (Aug 12–16) ✅ COMPLETED (P1.2-P1.4 + P2.1-P2.3)
- ✅ COMPLIANCE module (enhance SECURITY_ENGINEER) — Commit b9d90bc
- ✅ INFRASTRUCTURE_ENGINEER.prompt.md (create new agent) — Commit cab202d
- ✅ Refactoring flow (extend WORKFLOW.yaml) — Commit bdf5adc
- ✅ TESTING_CHECKLIST Phases 12-14 added — Commit 5199297
- ✅ Cross-project dependencies (REPO_ANALYST) — Commit 42d6b6f
- ✅ Team maturity signal (SENIOR_DEV) — Commit 42d6b6f
- ✅ Hotfix/emergency flow (WORKFLOW.yaml) — Commit 42d6b6f
- ✅ TESTING_CHECKLIST Phases 15-17 added — Commit (latest)
- ✅ All P1 + P2 (7 items) implemented and tested — AHEAD OF SCHEDULE

### Week 3 (Aug 19–23) 🔍 FULL VERIFICATION
- [ ] Run comprehensive ai-team verification suite
- [ ] Self-test workflow validation
- [ ] Multi-project context initialization test
- [ ] All 19 testing phases manual verification
- [ ] Zero-regression check on existing flows
- [ ] Performance benchmark
- [ ] Prepare verification report

### Week 4 (Aug 26–30) 💡 OPTIONAL (P3)
- [ ] Optional: Documentation flow
- [ ] Optional: Confidence reasons
- [ ] Optional: Skills matrix
- [ ] v4.0 release preparation
- [ ] Final merge to master



---

## Testing Strategy

**New Tests to Add** (to TESTING_CHECKLIST.md):

| Phase | Test | Coverage |
|-------|------|----------|
| 11 | PERFORMANCE_ENGINEER flow | Participates in task + story; can block |
| 12 | COMPLIANCE sign-off | Blocks unsafe patterns; GDPR/HIPAA/PCI-DSS enforced |
| 13 | INFRASTRUCTURE_ENGINEER | Analyzes IaC; flags HA/DR issues |
| 14 | Refactoring flow | Behavior unchanged guarantee + coverage maintained |
| 15 | Cross-project deps | Detects impact across projects |
| 16 | Team maturity adjustment | Plan complexity scales with team level |
| 17 | Hotfix/emergency flow | Can expedite with SECURITY_ENGINEER approval |
| 18 | Multi-language performance | PERFORMANCE_ENGINEER handles Python/JS/Java/Go |

---

## Branch & PR Strategy

### Commits (one per improvement)
```
commit 1: feat: Add PERFORMANCE_ENGINEER agent (P1)
commit 2: feat: Add compliance module to SECURITY_ENGINEER (P1)
commit 3: feat: Add INFRASTRUCTURE_ENGINEER agent (P1)
commit 4: feat: Add refactoring work-type flow (P1)
commit 5: feat: Add cross-project dependency context (P2)
commit 6: feat: Add team maturity/skills signal (P2)
commit 7: feat: Add hotfix/emergency flow (P2)
commit 8: [optional] feat: Add documentation flow (P3)
commit 9: [optional] feat: Add confidence scoring reasons (P3)
commit 10: [optional] feat: Add skills matrix context (P3)
commit 11: docs: Update TESTING_CHECKLIST with new scenarios
commit 12: docs: Update IMPROVEMENT_PLAN with completion status
```

### PR Strategy
- PR 1 (Week 1): P1.1 + P1.2 (PERFORMANCE + COMPLIANCE)
- PR 2 (Week 2): P1.3 + P1.4 (INFRASTRUCTURE + REFACTORING)
- PR 3 (Week 3): P2.1 + P2.2 + P2.3 (CROSS-DEPS + MATURITY + HOTFIX)
- PR 4 (Week 4): Optional enhancements (DOCS + REASONS + SKILLS)

---

## Rollback Plan

If any improvement causes issues:
1. Revert commit: `git revert <commit-hash>`
2. Document issue in GitHub issue
3. Fix in separate commit
4. Test again

---

## Success Criteria

✅ All P1 items complete (3 new agents, 1 new flow)  
✅ All P2 items complete (3 enhancements)  
✅ TESTING_CHECKLIST updated with new scenarios  
✅ All new tests pass  
✅ IMPROVEMENT_PLAN document updated with status  
✅ Zero regressions in existing workflows  
✅ New flows tested on 3+ different projects (Django, Express, Spring)

---

## Version Increment

- **Current**: v3.0 (8 agents, 3 flows)
- **Target**: v4.0 (11 agents, 7 flows, 10 improvements)

Release notes will highlight:
- 3 new optional agents (PERFORMANCE, INFRASTRUCTURE, COMPLIANCE)
- 4 new work-type flows (REFACTORING, HOTFIX, DOCUMENTATION, cross-project awareness)
- Enhanced team input (maturity, skills, compliance requirements)
- Better confidence scoring (reasons + explanations)

---

**Next Action**: Start P1.1 — PERFORMANCE_ENGINEER agent creation

**Last Updated**: 2026-08-02 | **Status**: 🚀 IN PROGRESS
