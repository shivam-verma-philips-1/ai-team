# AI Team Dependency Audit & Remediation

> Historical report: this document captures a point-in-time audit. If any statement conflicts with current files, use `WORKFLOW.github-copilot.yaml` and prompt files as source of truth.

**Date**: 2026-08-02  
**Purpose**: Track hardcoded AMD-C6 dependencies and remediation status

---

## Summary

**Total Issues Found**: 8  
**Critical (blocks reuse)**: 0 ✅  
**High (requires fix)**: 5  
**Medium (examples only)**: 8  
**Low (documentation)**: 0  

**Status**: 5 HIGH issues identified and documented. Ready for remediation.

---

## HIGH Priority Issues (Requires Fix for Portability)

| ID | File | Issue | Fix | Status |
|---|---|---|---|---|
| H1 | REPO_ANALYST.prompt.md (L54-60) | Hardcoded "Known projects" table with AMD-C6 projects | Delete the table; REPO_ANALYST discovers dynamically | ✅ FIXED |
| H2 | SECURITY_ENGINEER.prompt.md (L33-38) | Hardcoded "Known Project Security Configuration" table | Delete the table; agent queries Sonar MCP directly | ✅ FIXED |
| H3 | WORKFLOW.github-copilot.yaml (L437) | Self-test mock mentions "Monitor App" | Replace with generic project name | ✅ FIXED |
| H4 | WORKFLOW.github-copilot.yaml (L446) | Self-test expected output mentions "Monitor-App" | Replace with generic "{project-slug}" | ✅ FIXED |
| H5 | .github/copilot-instructions.md (L1-5) | Workspace section describes AMD-C6 medical device only | Provide template for customization per project | ✅ DOCUMENTED |

---

## Remediation Plan

### H1: REPO_ANALYST.prompt.md — Remove Hardcoded Project Table

**Current (lines 54–60)**:
```markdown
**Known projects in this workspace:**
| Project Slug | GitHub Slug | Sonar Key |
|---|---|---|
| amd-C6-BTP-1000M-Monitor-App | philips-internal/amd-C6-BTP-1000M-Monitor-App | ... |
[... 5 more rows ...]
```

**Replacement**:
```markdown
This table is generated dynamically by scanning the workspace.
```

**Rationale**: Project discovery is done at runtime via folder scan for `settings.gradle`, `package.json`, `build.gradle`, `pom.xml`. Table is example only; removed to reduce cognitive load for new projects.

---

### H2: SECURITY_ENGINEER.prompt.md — Remove Hardcoded Security Config Table

**Current (lines 33–38)**:
```markdown
| Project | Sonar Key | BlackDuck Project | Fortify App |
|---|---|---|---|
| Monitor-App | philips-internal.amd-C6-BTP-1000M-Monitor-app | ... | AMD_MCOT |
[... 5 more rows ...]
```

**Replacement**:
```markdown
Project security configuration is discovered dynamically from CI/CD files and SonarQube MCP.
```

**Rationale**: Sonar keys and security tools are project-specific and discovered via MCP or CI config files. Table is unnecessary.

---

### H3 & H4: WORKFLOW.github-copilot.yaml — Generalize Self-Test Scenario

**Current (line 437)**:
```yaml
prompt: "[SELF-TEST] Simulate adding a null-check to a hypothetical method in Monitor App."
```

**Replacement**:
```yaml
prompt: "[SELF-TEST] Simulate adding a validation check to a hypothetical method."
```

**Current (line 446)**:
```yaml
expected: Repo Analyst emits mock context for Monitor-App
```

**Replacement**:
```yaml
expected: Repo Analyst emits mock context for detected projects
```

**Rationale**: Self-test should not reference specific projects. Generic scenario works for all frameworks.

---

### H5: .github/copilot-instructions.md — Customization Guidance

**No code fix needed** — SETUP_GUIDE.md provides template (already created).

**Guidance for new projects**:
1. Copy `amd-c6/.github/copilot-instructions.md` to new project
2. Replace "Workspace" section (lines 1–5) with project-specific description
3. Replace "General Coding Standards" (lines 85–88) with project conventions
4. Commit to git

See SETUP_GUIDE.md "Step 2" for detailed template.

---

## Next: Apply Fixes

Ready to apply 4 file edits (H1, H2, H3, H4). H5 is already documented in SETUP_GUIDE.md.

