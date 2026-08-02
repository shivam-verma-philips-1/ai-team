# AI Team v4.3 — Multi-Agent Orchestration System

**Status**: ✅ Active Standard | **Framework Support**: 95% | **Version**: 4.3

---

## 🚀 Quick Start (5 minutes)

### One Command Setup (PowerShell)
```powershell
pwsh -ExecutionPolicy Bypass -File .\setup-ai-team.ps1 -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force
```

This command copies ai-team into the target project, creates `.github/copilot-instructions.md`, prepares `artifacts/context/`, optionally writes `.vscode/mcp.json`, and generates `ai-team-bootstrap-next-steps.md` with context-prep chat commands.
It also writes a project-local context README and manifest under `artifacts/context/` so the stored context architecture is visible inside the project folder.
By default, it also scaffolds a scalable workspace architecture (`docs/architecture`, `docs/runbooks`, `.ai-team`, `artifacts/reports`, `artifacts/telemetry`, `scripts/automation`).

For a cleaner project root, keep generated assets inside `ai-team/`:

```powershell
pwsh -ExecutionPolicy Bypass -File .\setup-ai-team.ps1 -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force -SingleFolderMode
```

### Global Command (Run From Any Folder)
```powershell
# one-time install
pwsh -ExecutionPolicy Bypass -File .\install-ai-team-command.ps1

# reload profile in current shell
. $PROFILE.CurrentUserAllHosts

# use from anywhere
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force

# Optional: skip architecture scaffold
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force -SkipArchitectureScaffold
```

### Real Global CLI (Windows, macOS, Linux)
```powershell
# Windows
pwsh -ExecutionPolicy Bypass -File .\install-ai-team-global.ps1

# then from any folder
ai-team my-new-app
ai-team existing C:\path\to\existing-app
ai-team existing C:\path\to\existing-app --single-folder
ai-team existing C:\path\to\existing-app --single-folder --skip-online
ai-team refresh
ai-team refresh v3
ai-team self-update
ai-team self-update v3
```

```cmd
REM Windows CMD from repo root (no global install required)
ai-team.cmd refresh
ai-team.cmd self-update
```

```bash
# macOS / Linux
chmod +x ./install-ai-team-global.sh
./install-ai-team-global.sh

# then from any folder
ai-team my-new-app
ai-team existing /path/to/existing-app
```

This installs a real `ai-team` command into a user-local bin folder and updates shell PATH so the command works outside the cloned repository.

### One-Line Install From GitHub
```powershell
# Windows PowerShell / pwsh
irm https://raw.githubusercontent.com/shivam-verma-philips-1/ai-team/main/bootstrap-install.ps1 | iex
```

```bash
# macOS / Linux
curl -fsSL https://raw.githubusercontent.com/shivam-verma-philips-1/ai-team/main/bootstrap-install.sh | bash
```

These bootstrap scripts download the repository archive, run the global installer, and leave `ai-team` available from any folder.

Refresh behavior for already-bootstrapped projects:

- `ai-team refresh` downloads the latest ai-team from GitHub `main` and reapplies setup to the current folder.
- `ai-team refresh <git-ref>` downloads from that branch or tag-like ref first (for example `v3`) and then reapplies setup.
- `ai-team refresh --project C:\path\to\project` refreshes a different project path.
- add `--single-folder` if you want all generated ai-team assets kept under `ai-team/`.
- add `--skip-online` if you do not want `.github` issue templates, PR template, and governance workflow scaffolding.

Self-update behavior:

- `ai-team self-update` updates the global launcher to latest ai-team source and reapplies setup to the current project.
- `ai-team self-update <git-ref>` updates from a specific branch/tag-like ref first (for example `v3`), then reapplies setup.

GitHub web/mobile operations guide: [docs/ONLINE_GITHUB_COPILOT_MODE.md](docs/ONLINE_GITHUB_COPILOT_MODE.md)

Command reference: [docs/COMMANDS_README.md](docs/COMMANDS_README.md)

### Test It Now
```bash
# In VS Code Copilot chat:
test ai-team workflow

# Expected output:
[HEALTH: PASS]
```

### Use It (Any Project)
```bash
# Copy ai-team to your project
cp -r ai-team/ your-project/ai-team

# Customize .github/copilot-instructions.md (Workspace section)
# Edit: your-project/.github/copilot-instructions.md

# Test
test ai-team workflow
# Expected: [HEALTH: PASS]

# Use for any task
# Describe: [Your task, bug, or story]
# Expected: Full orchestration with PLAN GATE
```

For refresh and verification operators, use [docs/COMMANDS_README.md](docs/COMMANDS_README.md).

---

## 📚 Documentation

**Start here** (pick one based on your need):

| Document | Purpose | Time | When to Read |
|----------|---------|------|--------------|
| **[docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md)** | Deploy to new projects | 20 min | 🔥 First time onboarding |
| **[docs/PORTABILITY_ANALYSIS.md](docs/PORTABILITY_ANALYSIS.md)** | Framework support & portability | 15 min | Checking if your framework is supported |
| **[docs/TESTING_CHECKLIST.md](docs/TESTING_CHECKLIST.md)** | Verify everything works | 45 min | Before going to production |
| **[docs/FRONTEND_DESIGN_SKILL.md](docs/FRONTEND_DESIGN_SKILL.md)** | Deep frontend design method | 12 min | UI stories and redesign work |
| **[docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md](docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md)** | Skill priority map and rollout phases | 10 min | Skill integration and governance |
| **[docs/AWESOME_COPILOT_ADOPTION_MATRIX.md](docs/AWESOME_COPILOT_ADOPTION_MATRIX.md)** | Awesome Copilot source adoption and plugin governance | 10 min | Upcoming skill/plugin expansion on v4.3 branch |
| **[docs/VERIFICATION_REPORT_V4_2.md](docs/VERIFICATION_REPORT_V4_2.md)** | Current verification baseline (v4.2) | 15 min | Current release validation |
| **[docs/RELEASE_READINESS_CHECKLIST.md](docs/RELEASE_READINESS_CHECKLIST.md)** | Go/No-Go checklist | 10 min | Final release decision |
| **[docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md)** | Historical verification (v3.0) | 20 min | Legacy audit context |
| **[docs/DEPENDENCY_AUDIT.md](docs/DEPENDENCY_AUDIT.md)** | What was fixed | 10 min | Understanding changes made |

---

## 🎯 What Is AI Team?

**AI Team** is a 10-agent orchestration system (8 core + 2 optional specialists) for engineering teams that:

- ✅ **Automates planning** — Break down tasks into actionable steps
- ✅ **Enforces security** — Mandatory sign-off before implementation
- ✅ **Coordinates specialists** — Core and optional agents with explicit activation rules
- ✅ **Works with any framework** — Python, JavaScript, Java, Android, Go, .NET, Rust, DevOps/IaC
- ✅ **Has zero setup** — Auto-activates in any VS Code workspace

---

## 🧠 The 10 Agents

| Agent | Role | Responsibility |
|-------|------|---|
| **TECH_LEAD** | Orchestration | Routes work, manages parallel teams, enforces PLAN GATE |
| **REPO_ANALYST** | Context gathering | Discovers projects, git history, PR guardrails |
| **SECURITY_ENGINEER** | Security | Scans for OWASP risks, can block unsafe plans |
| **SENIOR_ARCHITECT** | Architecture | Module boundaries, cross-project dependencies |
| **PRINCIPAL_ENGINEER** | Deep technical | Tech debt, edge cases, concurrency issues |
| **SENIOR_QA_ARCHITECT** | QA & AC validation | Acceptance criteria, test strategy |
| **SENIOR_DEV** | Implementation | File-level change planning (no premature code) |
| **SENIOR_UI_UX_ENGINEER** | UX (conditional) | UI coherence, accessibility, state management |
| **PERFORMANCE_ENGINEER** | Performance (optional) | Complexity, latency, memory, throughput risks |
| **INFRASTRUCTURE_ENGINEER** | Infrastructure (optional) | IaC, deployment, scalability, HA/DR, cost |

---

## 💡 Core Concepts

### Integrated Skills (Start Implementation)

Current Must-have integrations:

- frontend-design
- webapp-testing
- mcp-builder
- skill-creator
- claude-api (Anthropic-first API branch)

These are integrated as role-level behavior and workflow routing hints. PLAN GATE and flow ordering are unchanged.

Deferred to phase-later (document/artifact/media-heavy skills):

- docx, pdf, pptx, xlsx
- web-artifacts-builder, theme-factory, brand-guidelines
- canvas-design, algorithmic-art, slack-gif-creator, internal-comms

Deferred skills can only be activated through the documented promotion gate process.

See [docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md](docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md) for full ownership, triggers, and promotion criteria.

### Awesome Copilot Overlay (Upcoming Track)

On branch `feature/awesome-copilot-adoption-v4.3`, a curated overlay is defined for governance and security-first expansion from github/awesome-copilot.

Must-have overlay candidates:

- agent-governance
- agent-owasp-compliance
- mcp-security-audit
- mcp-implementation-security-review
- github-actions-hardening
- doublecheck

Plugin/skill promotion remains gated. Deferred packs are not auto-activated and must pass the same owner/sign-off and deterministic verification process.

See [docs/AWESOME_COPILOT_ADOPTION_MATRIX.md](docs/AWESOME_COPILOT_ADOPTION_MATRIX.md) for ownership, trigger conditions, and deferred plugin policy.

### Work-Type Flows

**Bug**: Reproduce → Analyze → Root-cause → Fix Plan → ⏸ PLAN GATE → Implement  
**Story**: AC Validation → Analyze → Decompose → Plan → ⏸ PLAN GATE → Implement  
**Task**: Scope Clarity → Analyze → Plan → ⏸ PLAN GATE → Implement  
**Refactoring**: Scope Guardrails → Analyze → Refactor Plan → ⏸ REFACTORING PLAN GATE → Implement  
**Hotfix/Emergency**: Critical Intake → Quick/Full Analysis → Hotfix Plan → ⏸ HOTFIX PLAN GATE (or expedited path) → Implement  

### The PLAN GATE

No code is written until:
1. ✅ All required agents have analyzed and responded
2. ✅ A comprehensive plan is presented
3. ✅ Security engineer signs off (can block if risky)
4. ✅ User explicitly approves ("approve" in chat)

### Context System

- **First run**: Initializes project context (git history, PR patterns, Sonar data)
- **Subsequent runs**: Loads context from cache (fast)
- **Staleness check**: Warns if context > 7 days old

---

## 🚢 Framework Support

| Framework | Status | Notes |
|-----------|--------|-------|
| **Python** (FastAPI, Django, Flask) | ✅ Ready | Fully tested |
| **Node.js** (React, Express, Next.js) | ✅ Ready | Fully tested |
| **Java** (Spring, Quarkus, Micronaut) | ✅ Ready | Fully tested |
| **Android** (Gradle/Kotlin) | ✅ Ready | Fully tested |
| **DevOps/IaC** (Terraform, Ansible) | ✅ Ready | Fully tested |
| **.NET** (C#/ASP.NET) | ⚠️ Minor fix | Add `.sln`, `.csproj` to discovery |
| **Go** | ⚠️ Minor fix | Add `go.mod` to discovery |
| **Rust** | ⚠️ Minor fix | Add `Cargo.toml` to discovery |

**See [docs/PORTABILITY_ANALYSIS.md](docs/PORTABILITY_ANALYSIS.md) for detailed framework matrix.**

---

## 📁 Folder Structure

```
ai-team/
├── README.md                        ← You are here
│
├── [Core Files — Deploy These]
├── TECH_LEAD.prompt.md              (Orchestration engine)
├── REPO_ANALYST.prompt.md           (Context gathering)
├── SECURITY_ENGINEER.prompt.md      (Security analysis)
├── SENIOR_ARCHITECT.prompt.md       (Architecture decisions)
├── PRINCIPAL_ENGINEER.prompt.md     (Deep technical)
├── SENIOR_QA_ARCHITECT.prompt.md    (QA & AC validation)
├── SENIOR_DEV.prompt.md             (Implementation planning)
├── SENIOR_UI_UX_ENGINEER.prompt.md  (UX coherence)
├── PERFORMANCE_ENGINEER.prompt.md    (Performance analysis)
├── INFRASTRUCTURE_ENGINEER.prompt.md (Infrastructure analysis)
├── WORKFLOW.github-copilot.yaml     (Orchestration DAG)
│
├── docs/                            ← Documentation subfolder
│   ├── SETUP_GUIDE.md               (Onboarding guide)
│   ├── PORTABILITY_ANALYSIS.md      (Framework support)
│   ├── TESTING_CHECKLIST.md         (Verification procedures)
│   ├── VERIFICATION_REPORT.md       (Production sign-off)
│   └── DEPENDENCY_AUDIT.md          (Audit trail)
```

---

## ✨ Key Features

### Parallel Agent Audit System
All agents respond in parallel. Tech Lead verifies none are missing and reports confidence scores.

### Security Sign-Off Gates
Security Engineer can **BLOCK** unsafe plans:
- 🚫 BLOCKED — Stop, fix security issues first
- ⚠️ REVIEW REQUIRED — Proceed with caution; manual security review needed
- ✅ CLEAR — Safe to proceed

### MCP Fallback Paths
Works **with or without** GitHub/Sonarqube MCP:
- GitHub unavailable → Uses git-only (local history)
- Sonarqube unavailable → Manual code review with lower confidence
- Both unavailable → Proceed with fallback; user sees degraded quality

### Context Caching
- **First task**: Initializes context (2-3 minutes)
- **Subsequent tasks**: Loads from cache (30 seconds)
- **Staleness check**: Rebuilds if > 7 days old

---

## 📖 How to Get Started

### For Existing Projects in a Multi-Repo Folder
1. Read [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md) and choose the existing-project adoption track
2. Run `test ai-team workflow` in Copilot chat
3. Run one real task to initialize context and cross-project dependency artifacts

### For a New Project (Any Framework)
1. Copy `ai-team/` folder (10 agent prompts + workflow; docs/ is reference)
2. Follow Quick Start above (5 minutes)
3. See [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md) for customization

### For Team Onboarding
1. Share this README
2. Point to [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md) for step-by-step onboarding
3. Run `test ai-team workflow` to verify it works

---

## 🔍 Verify It Works

```bash
# In VS Code Copilot chat:
test ai-team workflow

# Expected output:
[SELF-TEST MODE] Running dry-run workflow verification...
[CONTEXT-INIT: MCP probe → github=✅ sonarqube=✅ ...]
[All 10 steps fire...]
[HEALTH: PASS]

# If you see [HEALTH: PASS], you're ready to go!
```

---

## 🎓 Next Steps

1. **Test it** → Run `test ai-team workflow`
2. **Use it** → Describe any task, bug, or story
3. **Deploy it** → Copy to other projects using [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md)
4. **Customize it** → Add domain-specific security rules (HIPAA, PCI-DSS, etc.)

---

## 📞 Need Help?

| Issue | Document |
|-------|-----------|
| "How do I set it up?" | [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md) |
| "What frameworks does it support?" | [docs/PORTABILITY_ANALYSIS.md](docs/PORTABILITY_ANALYSIS.md) |
| "How do I verify it's working?" | [docs/TESTING_CHECKLIST.md](docs/TESTING_CHECKLIST.md) |
| "What quality level is this?" | [docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md) |
| "What hardcoded dependencies were removed?" | [docs/DEPENDENCY_AUDIT.md](docs/DEPENDENCY_AUDIT.md) |

---

## 📊 Quick Stats

- **10 agents** (8 core + 2 optional specialists)
- **5 work-type flows** (bug, story, task, refactoring, hotfix)
- **Plan-gate-first** orchestration across all flows
- **95% framework-agnostic** (language/framework independent)
- **0 hardcoded workspace dependencies** (fully portable)
- **5 comprehensive guides** (setup, testing, portability, audit, verification)

---

## ✅ Status

```
╔═════════════════════════════════════╗
║   AI TEAM v4.3 — ACTIVE STANDARD   ║
╠═════════════════════════════════════╣
║ Quality:        All tests PASS ✅   ║
║ Portability:    95% framework-agnostic ✅ |
║ Security:       Sign-off gates active ✅ |
║ Documentation:  Complete ✅         ║
║ Ready to use:   YES ✅              ║
╚═════════════════════════════════════╝
```

---

**Version**: 4.3 | **Last Updated**: 2026-08-02 | **Status**: Active Standard

**Get started**: `test ai-team workflow` → expect `[HEALTH: PASS]`
