# AI Team v5.2 — Hybrid Multi-Agent SDLC System

**Status**: ✅ Active Standard | **Framework Support**: 95% | **Version**: 5.2.0

## Lifecycle and operating model

Codex automatically picks up engineering work when the project-root `AGENTS.md` references `ai-team/WORKFLOW.codex.yaml`; no trigger phrase is required. The canonical `WORKFLOW.yaml` selects the smallest roster, batches work to live subagent capacity, waits for every dispatched agent, and always includes security participation. Session-start hooks are best-effort reminders; `AGENTS.md` is authoritative.

Use `preview` before changing an existing project. `master` and unsigned or offline-unverified packages are preview-only: install/update require a trusted release manifest and attestation. Offline verification can run `doctor` and manifest checks, but cannot authorize an untrusted package. Deployment preserves project-owned instructions, MCP configuration, context, gate state, architecture, overrides, and runbooks; interrupted transactions recover from their journal. See [the migration guide](docs/MIGRATION_5_2.md), [command reference](docs/COMMANDS_README.md), and [support matrix](docs/RUNTIME_SUPPORT_MATRIX.md).
Protected project state is never overwritten during refresh.
Lifecycle commands use deterministic exit codes for success, usage errors, trust failures, and recovery failures; see the command reference.

---

## 🚀 Quick Start (5 minutes)

### One Command Setup (PowerShell)
```powershell
pwsh -ExecutionPolicy Bypass -File .\setup-ai-team.ps1 -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force
```

This command copies ai-team into the target project, adds an idempotent AI Team block to project-root `AGENTS.md` for automatic Codex activation, creates `.github/copilot-instructions.md`, scaffolds `.github/agents/` and `.github/hooks/`, prepares `ai-team/runtime/context/`, optionally writes `.vscode/mcp.json`, and generates `ai-team/bootstrap-next-steps.md` with context-prep chat commands.
It also writes a project-local context README and manifest under `ai-team/runtime/context/` so the stored context architecture is visible inside the ai-team package.
By default, the generated project keeps visible ai-team assets inside the `ai-team/` folder, with optional internal scaffold under `ai-team/architecture/`, `ai-team/runbooks/`, and `ai-team/runtime/`.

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

Command reference: [docs/COMMANDS_README.md](docs/COMMANDS_README.md)

### Test It Now
```bash
# In Codex or VS Code Copilot chat:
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

### CI Verification (PR + Master)

This repository now includes required GitHub Actions workflows:

The single canonical workflow contract is `ai-team/WORKFLOW.yaml`; platform adapters and role prompts also live in `ai-team/`.
Root-level workflow/prompt files are retained as compatibility mirrors during migration.

- `.github/workflows/ai-team-ci-verification.yml`
	- Runs on pull request events (`opened`, `synchronize`, `reopened`) and pushes to `master`
	- Enforces:
		- workflow contract checks
		- mocked transcript checks for `bug`, `story`, `task`, `refactoring`, `hotfix`
		- policy/security and hallucination/token-cost checks
		- executable coverage >= 90%
		- aggregate rule-check coverage >= 90%
- `.github/workflows/ai-team-self-review.yml`
	- Runs on schedule, manual dispatch, and pull request events
	- Produces a full-project improvement report artifact
	- Optionally runs model-assisted review with Claude/GPT when `ANTHROPIC_API_KEY` or `OPENAI_API_KEY` secrets are configured

Local reproduction command:

```powershell
pwsh -ExecutionPolicy Bypass -File .\scripts\ci\Invoke-CiVerification.ps1 -RepoRoot .
```

---

## 📚 Documentation

**Start here** (pick one based on your need):

| Document | Purpose | Time | When to Read |
|----------|---------|------|--------------|
| **[docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md)** | Deploy to new projects | 20 min | 🔥 First time onboarding |
| **[docs/PROJECT_STRUCTURE.md](docs/PROJECT_STRUCTURE.md)** | Repository layout and scalability conventions | 8 min | Extending structure/CI safely |
| **[docs/PORTABILITY_ANALYSIS.md](docs/PORTABILITY_ANALYSIS.md)** | Framework support & portability | 15 min | Checking if your framework is supported |
| **[docs/RUNTIME_SUPPORT_MATRIX.md](docs/RUNTIME_SUPPORT_MATRIX.md)** | VS Code vs GitHub CLI vs GitHub web support model | 8 min | Choosing the right runtime surface |
| **[docs/STOP_SLOP_ADOPTION.md](docs/STOP_SLOP_ADOPTION.md)** | Current `stop-slop` integration vs upstream package status | 6 min | Copy-quality skill verification |
| **[docs/TESTING_CHECKLIST.md](docs/TESTING_CHECKLIST.md)** | Verify everything works | 45 min | Before going to production |
| **[docs/FEATURE_DEV_SKILL.md](docs/FEATURE_DEV_SKILL.md)** | Structured feature planning workflow adapted from Claude's feature-dev plugin | 12 min | New features, unclear stories, architecture-heavy tasks |
| **[docs/FRONTEND_DESIGN_SKILL.md](docs/FRONTEND_DESIGN_SKILL.md)** | Deep frontend design method | 12 min | UI stories and redesign work |
| **[docs/OBSIDIAN_SKILL.md](docs/OBSIDIAN_SKILL.md)** | Obsidian knowledge management skill | 10 min | Vault docs, ADRs, knowledge base work |
| **[docs/PERSISTENT_MEMORY_SKILL.md](docs/PERSISTENT_MEMORY_SKILL.md)** | Persistent memory across sessions | 10 min | Context recovery, session continuity |
| **[docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md](docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md)** | Skill priority map and rollout phases | 10 min | Skill integration and governance |
| **[docs/VERIFICATION_REPORT_V4_2.md](docs/VERIFICATION_REPORT_V4_2.md)** | Current verification baseline (v4.2) | 15 min | Current release validation |
| **[docs/RELEASE_READINESS_CHECKLIST.md](docs/RELEASE_READINESS_CHECKLIST.md)** | Go/No-Go checklist | 10 min | Final release decision |
| **[docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md)** | Historical verification (v3.0) | 20 min | Legacy audit context |
| **[docs/DEPENDENCY_AUDIT.md](docs/DEPENDENCY_AUDIT.md)** | What was fixed | 10 min | Understanding changes made |

---

## 🎯 What Is AI Team?

**AI Team** is a hybrid SDLC orchestration system for engineering teams that:

- ✅ **Uses a 4-phase backbone** — Planner -> Coder -> Reviewer -> Tester
- ✅ **Enforces security** — Mandatory sign-off before implementation
- ✅ **Pulls specialists on demand** — Advisors join only when the task warrants it
- ✅ **Works with any framework** — Python, JavaScript, Java, Android, Go, .NET, Rust, DevOps/IaC
- ✅ **Supports true subagent fan-out** — VS Code custom agents enable context-isolated delegation

---

## 🧠 The Hybrid Runtime

| Agent | Role | Responsibility |
|-------|------|---|
| **orchestrator** | Control plane | Routes subagents, manages fan-out/fan-in, owns PLAN GATE |
| **planner** | SDLC planning | Classifies work, decomposes tasks, prepares the approval package |
| **coder** | Implementation | Executes one approved task at a time |
| **reviewer** | Technical review | Pressure-tests diffs, risks, and architecture fit |
| **tester** | Verification | Validates behavior and blocks closure without evidence |

Advisor pool: `security-advisor` (mandatory gate), `architect-advisor`, `principal-advisor`, `performance-advisor`, `infrastructure-advisor`, and `uiux-advisor`.

## Runtime Support

The hybrid runtime has one canonical contract with thin client adapters:

- **Codex**: Full project-local support. A generated `AGENTS.md` automatically routes engineering prompts through `ai-team/WORKFLOW.codex.yaml`, Codex subagents, and the canonical PLAN GATE.
- **VS Code Copilot Chat**: Full support. `ai-team/WORKFLOW.github-copilot.yaml` binds the canonical workflow to `.github/agents/`, `.github/hooks/`, and the hook-backed PLAN GATE state file.
- **GitHub CLI (`gh`)**: Companion support. Use it for branch, PR, review, and CI operations around the same workflow.
- **GitHub Copilot on github.com**: Fallback support. Use the Copilot adapter, canonical workflow, and prompt pack as a manual orchestration contract because custom agents and hooks are not executed there.

See [docs/RUNTIME_SUPPORT_MATRIX.md](docs/RUNTIME_SUPPORT_MATRIX.md) for the operating plan by client.

---

## 💡 Core Concepts

### Integrated Skills (Start Implementation)

Current Must-have integrations:

- feature-dev
- frontend-design
- webapp-testing
- mcp-builder
- skill-creator
- claude-api (Anthropic-first API branch)
- ui-ux-pro-max (advanced design-system and industry-aware UX reasoning)
- stop-slop (AI-writing artifact and cliché removal for user-facing copy)
- context-engineering (context-window, memory, tool-design, and evaluation patterns)
- obsidian (Obsidian vault knowledge management — from [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills))
- persistent-memory (Session context persistence — from [thedotmack/claude-mem](https://github.com/thedotmack/claude-mem))
- brainstorming (design refinement before coding — [obra/superpowers](https://github.com/obra/superpowers))
- test-driven-development (RED-GREEN-REFACTOR cycle — [obra/superpowers](https://github.com/obra/superpowers))
- systematic-debugging (4-phase root-cause process — [obra/superpowers](https://github.com/obra/superpowers))
- llm-council (5-advisor multi-perspective analysis — [aiwithremy/claude-skills-llm-council](https://github.com/aiwithremy/claude-skills-llm-council) / [agent-council](https://mcpmarket.com/tools/skills/agent-council))
- playwright (browser automation & E2E testing — [lackeyjb/playwright-skill](https://github.com/lackeyjb/playwright-skill))
- verification-before-completion (evidence-before-claims gate — [obra/superpowers](https://github.com/obra/superpowers))
- requesting-code-review / receiving-code-review (severity-taxonomy review loop — [obra/superpowers](https://github.com/obra/superpowers))
- writing-plans (Global Constraints, per-task Interfaces, no-placeholder plans — [obra/superpowers](https://github.com/obra/superpowers))
- subagent-driven-development (progress ledger + capped 5-round fix loop — [obra/superpowers](https://github.com/obra/superpowers))
- dispatching-parallel-agents (independent-domain fan-out — [obra/superpowers](https://github.com/obra/superpowers))
- using-git-worktrees / finishing-a-development-branch (branch lifecycle — [obra/superpowers](https://github.com/obra/superpowers))
- writing-skills / using-ai-team (skill-TDD authoring + session bootstrap — [obra/superpowers](https://github.com/obra/superpowers))

All `obra/superpowers`-derived skills live in discoverable `ai-team/skills/<name>/SKILL.md` files (see the `skill_library` map in `ai-team/WORKFLOW.yaml`); role prompts reference them rather than embedding their process.

These are integrated as role-level behavior and workflow routing hints. PLAN GATE and flow ordering are unchanged.
In GitHub Copilot, trigger feature-dev by starting the prompt with `feature-dev:` or by asking ai-team to run the feature-dev planning cycle for a new feature before implementation.

Deferred to phase-later (document/artifact/media-heavy skills):

- docx, pdf, pptx, xlsx
- web-artifacts-builder, theme-factory, brand-guidelines
- canvas-design, algorithmic-art, slack-gif-creator, internal-comms

Deferred skills can only be activated through the documented promotion gate process.

See [docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md](docs/ANTHROPIC_SKILLS_ADOPTION_MATRIX.md) for full ownership, triggers, and promotion criteria.

### Work-Type Flows

**Bug**: Reproduce → Analyze → Root-cause → Fix Plan → ⏸ PLAN GATE → Implement  
**Story**: AC Validation → Analyze → Decompose → Plan → ⏸ PLAN GATE → Implement  
**Task**: Scope Clarity → Analyze → Plan → ⏸ PLAN GATE → Implement  
**Refactoring**: Scope Guardrails → Analyze → Refactor Plan → ⏸ REFACTORING PLAN GATE → Implement  
**Hotfix/Emergency**: Critical Intake → Quick/Full Analysis → Hotfix Plan → ⏸ HOTFIX PLAN GATE → Implement

### The PLAN GATE

No code is written until:
1. ✅ All required agents have analyzed and responded
2. ✅ A comprehensive plan is presented
3. ✅ For Story/Task/new-project work, the requirements doc bundle is presented (PRD, TRD, App flow, UI/UX brief, Backend schema, Implementation plan)
4. ✅ Security engineer signs off (can block if risky)
5. ✅ User explicitly approves ("approve" in chat)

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
├── WORKFLOW.yaml                    (Canonical orchestration DAG)
├── WORKFLOW.codex.yaml              (Thin Codex adapter)
├── WORKFLOW.github-copilot.yaml     (Thin Copilot adapter)
│
├── docs/                            ← Documentation subfolder
│   ├── SETUP_GUIDE.md               (Onboarding guide)
│   ├── PORTABILITY_ANALYSIS.md      (Framework support)
│   ├── TESTING_CHECKLIST.md         (Verification procedures)
│   ├── FRONTEND_DESIGN_SKILL.md     (Frontend design skill spec)
│   ├── OBSIDIAN_SKILL.md            (Obsidian knowledge management skill spec)
│   ├── PERSISTENT_MEMORY_SKILL.md   (Persistent memory skill spec)
│   ├── ANTHROPIC_SKILLS_ADOPTION_MATRIX.md (Skill governance)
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
2. Run `test ai-team workflow` in Codex or Copilot chat
3. Run one real task to initialize context and cross-project dependency artifacts

### For a New Project (Any Framework)
1. Copy `ai-team/` folder (10 role prompts + canonical workflow and adapters; docs/ is reference)
2. Follow Quick Start above (5 minutes)
3. See [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md) for customization

### For Team Onboarding
1. Share this README
2. Point to [docs/SETUP_GUIDE.md](docs/SETUP_GUIDE.md) for step-by-step onboarding
3. Run `test ai-team workflow` to verify it works

---

## 🔍 Verify It Works

```bash
# In Codex or VS Code Copilot chat:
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
- **10 integrated skills** (frontend-design, webapp-testing, mcp-builder, skill-creator, claude-api, ui-ux-pro-max, stop-slop, context-engineering, obsidian, persistent-memory)
- **Plan-gate-first** orchestration across all flows
- **95% framework-agnostic** (language/framework independent)
- **0 hardcoded workspace dependencies** (fully portable)
- **7 comprehensive guides** (setup, testing, portability, audit, verification, obsidian skill, persistent memory skill)

---

## ✅ Status

```
╔═════════════════════════════════════╗
║   AI TEAM v5.2 — ACTIVE STANDARD   ║
╠═════════════════════════════════════╣
║ Quality:        All tests PASS ✅   ║
║ Portability:    95% framework-agnostic ✅ |
║ Security:       Sign-off gates active ✅ |
║ Skills:         10 must-have skills ✅  ║
║ Documentation:  Complete ✅         ║
║ Ready to use:   YES ✅              ║
╚═════════════════════════════════════╝
```

---

**Version**: 5.2.0 | **Last Updated**: 2026-08-08 | **Status**: Active Standard

**Get started**: `test ai-team workflow` → expect `[HEALTH: PASS]`

