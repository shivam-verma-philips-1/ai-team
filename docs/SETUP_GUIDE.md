# AI Team Setup Guide — Existing + New Projects (Shared-Root Model)

**Version**: 4.2  
**Last Updated**: 2026-08-02  
**Target Audience**: Engineering teams, DevOps teams, DevSecOps teams, any framework/language

---

## Quick Start (5 minutes)

### One-Command Bootstrap (PowerShell)

From the ai-team repository root, run:

```powershell
pwsh -ExecutionPolicy Bypass -File .\setup-ai-team.ps1 -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force
```

Optional: install a global command so you can run setup from any folder:

```powershell
pwsh -ExecutionPolicy Bypass -File .\install-ai-team-command.ps1
. $PROFILE.CurrentUserAllHosts
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force
```

What it does:

- Copies ai-team files into `your-project/ai-team`
- Creates or updates only the setup-managed block in project-root `AGENTS.md` so Codex automatically activates AI Team for engineering prompts
- Creates/updates `.github/copilot-instructions.md`
- Creates `ai-team/runtime/context/` and `.vscode/` when an MCP template is requested
- Writes a project-local `ai-team/runtime/context/README.md` and `ai-team/runtime/context/ai-team-context-manifest.md`
- Optionally writes `.vscode/mcp.json` template
- Creates `ai-team/bootstrap-next-steps.md` with context initialization commands
- Scaffolds scalable workspace architecture folders by default:
  - `ai-team/architecture/adr`
  - `ai-team/runbooks`
  - `ai-team/runtime/policies`, `ai-team/runtime/overrides`, `ai-team/runtime/templates`

To skip architecture scaffolding:

```powershell
Setup-AITeam -TargetProjectPath "C:\path\to\your-project" -CreateMcpTemplate -Force -SkipArchitectureScaffold
```

### Command Reference

See [docs/COMMANDS_README.md](COMMANDS_README.md) for the full setup, refresh, and verification command set.

If you just want to get started:

```bash
# 1. Copy ai-team folder to your workspace
cp -r source-workspace/ai-team your-project/ai-team

# 2. Copy .github/copilot-instructions.md (customize it)
cp source-workspace/.github/copilot-instructions.md your-project/.github/copilot-instructions.md
# EDIT the Workspace section and General Coding Standards

# Also merge the AI Team managed block from source-workspace/AGENTS.md
# into your-project/AGENTS.md for Codex automatic activation.

# 3. Create context folder
mkdir -p your-project/ai-team/runtime/context

# 4. Configure MCP in VS Code
# Open .vscode/mcp.json and add your GitHub + Sonarqube connection

# 5. Test
# In Codex or Copilot chat, type: test ai-team workflow
# Expected: [HEALTH: PASS]

# 6. Initialize context
# Describe any task in your codebase
# Expected: [CONTEXT: initialized for N projects — ready]
```

Done! ai-team is now active.

---

## Recommended Deployment Model (Multi-Repo Folders)

Use one shared `ai-team/` package at the workspace root when multiple repositories are interconnected.

- Keep orchestration files centralized in one place.
- Keep per-project context in `ai-team/runtime/context/{project}/`.
- Use `base/cross-project-dependencies.md` to manage sequencing between repos.

### Track A — Existing Project Adoption

1. Keep the shared root `ai-team/` package in the workspace root.
2. Run `test ai-team workflow`.
3. Run one real task/bug/story to initialize context artifacts.
4. Verify cross-project dependency artifacts are created for multi-project workspaces.
5. Migrate any old local workflow docs to v4.2 naming (10 agents, 5 flows).

### Track B — New Project Bootstrap

1. Copy the shared `ai-team/` package to the new workspace root.
2. Create and customize `.github/copilot-instructions.md`.
3. Configure MCP servers (`github`, optional `sonarqube`, optional `azure-devops`).
4. Run self-test and then first real request to generate context.

---

## Step-by-Step Setup (20 minutes)

### Step 1 — Copy the AI Team Folder

The `ai-team/` folder is self-contained and has no dependencies on any specific workspace.

```bash
cp -r path/to/source-workspace/ai-team your-project/ai-team
```

**Folder structure**:
```
your-project/
  AGENTS.md                              ← Codex automatic activation
  ai-team/
    TECH_LEAD.prompt.md
    REPO_ANALYST.prompt.md
    SECURITY_ENGINEER.prompt.md
    SENIOR_ARCHITECT.prompt.md
    PRINCIPAL_ENGINEER.prompt.md
    SENIOR_QA_ARCHITECT.prompt.md
    SENIOR_DEV.prompt.md
    SENIOR_UI_UX_ENGINEER.prompt.md
    WORKFLOW.yaml
    WORKFLOW.codex.yaml
    WORKFLOW.github-copilot.yaml
    PORTABILITY_ANALYSIS.md            ← reference only
    TESTING_CHECKLIST.md               ← reference only
    SETUP_GUIDE.md                     ← this file
```

### Step 2 — Configure Codex and Copilot Instructions

The setup command adds an AI Team managed block to `AGENTS.md`. Codex discovers this project instruction file automatically and routes ordinary engineering prompts through `WORKFLOW.codex.yaml` and the canonical `WORKFLOW.yaml`. Existing instructions outside the managed markers are preserved.

When installing manually, merge the block delimited by `BEGIN AI-TEAM MANAGED BLOCK` and `END AI-TEAM MANAGED BLOCK` from this repository's `AGENTS.md` into the target project's root `AGENTS.md`.

For GitHub Copilot, create `.github/copilot-instructions.md` as follows.

This file auto-activates the ai-team for every Copilot prompt in your workspace.

```bash
mkdir -p your-project/.github
cp source-workspace/.github/copilot-instructions.md your-project/.github/copilot-instructions.md
```

**Edit `your-project/.github/copilot-instructions.md`**:

Replace the entire "Workspace" section (lines 1–5) with your project info:

```markdown
# GitHub Copilot Workspace Instructions — [Your Team Name]

## Workspace
[Describe your project: tech stack, purpose, team structure]

Example for Python/FastAPI:
Multi-repo data platform workspace (API service, ETL pipeline, Data warehouse).
Language stack: Python (3.10+), FastAPI, Pydantic, PostgreSQL, Apache Airflow.

Example for Node.js/React:
Full-stack e-commerce platform (React frontend, Express backend, PostgreSQL).
Language stack: TypeScript, React 18, Express.js, Jest testing.

Example for .NET/Azure:
Cloud-native microservices on Azure (C#/.NET 7, Azure Functions, CosmosDB).
Language stack: C#, .NET 7, Azure SDK, xUnit testing.
```

Replace "General Coding Standards" (lines 85–88) with your team's standards:

```markdown
## General Coding Standards
- Keep changes surgical; do not refactor unrelated code.
- Follow [Your Team Repo Standards Wiki Link].
- Every change must have corresponding unit tests and code review sign-off.
- Flag cross-service impacts explicitly.
- Security: [your domain-specific rules]
  - For medical devices: HIPAA compliance, secure BLE pairing
  - For fintech: PCI-DSS, encrypted data at rest
  - For SaaS: OWASP Top 10, input validation
```

### Step 3 — Create ai-team/runtime/context Folder

The ai-team stores project context here. Create the folder:

```bash
mkdir -p your-project/ai-team/runtime/context
```

**Note**: On first task/bug/story in your project, TECH_LEAD will auto-create per-project sub-folders:
```
ai-team/runtime/context/
  your-project-name-1/
    meta.yaml
    base/
    architect/
    engineer/
    qa/
    dev/
    security/
  your-project-name-2/
    [same structure]
```

The bootstrap now also leaves a durable project-local context README and manifest in `ai-team/runtime/context/` so operators can inspect the context architecture before the first workflow run.

### Step 4 — Configure MCP (GitHub + Sonarqube)

The ai-team uses two MCP servers (if available):

#### 4a. GitHub MCP (for PR history, CodeQL, code search)

**Check if already configured**:
```bash
cat .vscode/mcp.json | grep github
```

**If missing, add to `.vscode/mcp.json`**:
```json
{
  "mcpServers": {
    "github": {
      "type": "http",
      "url": "https://api.githubcopilot.com/mcp/"
    }
  }
}
```

**Note**: GitHub MCP is built into VS Code Copilot (GitHub Copilot extension). If you have Copilot, you have GitHub MCP automatically.

#### 4b. SonarQube MCP (for code quality, security hotspots, OWASP risks)

**Check if your org has SonarQube**:
```bash
curl -I https://your-sonarqube-url/api/system/status
# If 200 OK → SonarQube is available
```

**If available, add to `.vscode/mcp.json`**:
```json
{
  "mcpServers": {
    "sonarqube": {
      "command": "npx",
      "args": ["-y", "sonarqube-mcp-server@latest"],
      "env": {
        "SONARQUBE_URL": "https://your-sonarqube-url",
        "SONARQUBE_TOKEN": "your-token-here"
      }
    }
  }
}
```

**How to get your Sonarqube token**:
1. Go to your SonarQube instance
2. Click your avatar → My Account → Security
3. Generate a new token (or use existing)
4. Copy token into `.vscode/mcp.json`

**If SonarQube is not available**:
- ai-team still works (MCP fallback to manual review)
- Security Engineer will flag confidence ≤ 0.5 when analyzing security risks
- Run `test ai-team workflow` to verify fallback works

### Step 5 — Delete Workspace-Specific Examples (Optional but Recommended)

The ai-team includes project-specific examples in some docs. These are **not used** by the core logic, but for clarity, you can remove them:

```bash
# These are safe to delete:
rm ai-team/PORTABILITY_ANALYSIS.md
rm ai-team/TESTING_CHECKLIST.md
rm ai-team/SETUP_GUIDE.md

# Or keep them for reference:
# (no harm; they're documentation only)
```

### Step 6 — Run the Workflow Self-Test

Open Copilot chat in VS Code and type:

```
test ai-team workflow
```

**Expected Output**:
```
[SELF-TEST MODE] Running dry-run workflow verification. No code will be generated.
[SELF-TEST] Simulate [your project example].

Step 1: context_detect
Step 2: mcp_probe
  [MCP-PROBE: github=✅ sonarqube=✅ azure-devops=❌]
...
[All 10 steps fire...]

## Workflow Health Report
### Overall Health: PASS
```

**If PASS**: ✅ ai-team is active and ready.  
**If PARTIAL**: ⚠️ One agent is missing or confidence is low. Check MCP config.  
**If FAIL**: 🚫 Workflow did not complete. See troubleshooting below.

---

## Step 7 — Initialize Project Context (First Real Task)

Describe any real task, bug, or feature in your project:

```
User prompt:   Add email notifications to the user account settings page.
Expected:      [CONTEXT: initializing for N projects]
```

**What happens**:
1. REPO_ANALYST scans your project(s) and gathers git history + PR guardrails
2. All 5 agents analyze and write context files to `ai-team/runtime/context/{project}/`
3. TECH_LEAD produces a PLAN GATE for your task
4. On subsequent tasks, context loads from cache (much faster)

**After initialization**:
```bash
ls ai-team/runtime/context/
# Output:
#   your-project-slug-1/
#   your-project-slug-2/
```

```bash
ls ai-team/runtime/context/your-project-slug-1/
# Output:
#   meta.yaml
#   base/
#   architect/
#   engineer/
#   qa/
#   dev/
#   security/
```

---

## Step 8 — Share with Team

Once verified, share these files with your team:

**Essential**:
- `ai-team/` folder (all prompt files)
- `AGENTS.md` (Codex activation; existing non-managed instructions preserved)
- `.github/copilot-instructions.md` (customized for your project)

**Optional (reference only)**:
- `PORTABILITY_ANALYSIS.md` (understand what's portable)
- `TESTING_CHECKLIST.md` (verify on new machines)
- `SETUP_GUIDE.md` (this file)

**How to share**:
```bash
# Push to your repo
git add AGENTS.md ai-team/ .github/copilot-instructions.md
git commit -m "Add ai-team multi-agent workflow"
git push origin main

# Team pulls and runs self-test
git pull origin main
# In Codex or Copilot: test ai-team workflow
```

---

## Customization Examples

### Python / FastAPI Project

**Step: Customize copilot-instructions.md**

```markdown
## Workspace
Multi-repo data platform (API service, ETL pipeline, warehouse).
Language stack: Python 3.10+, FastAPI, SQLAlchemy, pytest, PostgreSQL, Airflow.

## General Coding Standards
- PEP 8 style; use Black formatter and Ruff linter.
- All functions must have type hints (mypy strict mode).
- Unit test coverage ≥ 80%.
- Security: no hardcoded DB credentials; use environment variables.
  - Flag any SQL injection risk, XSS in web endpoints, unencrypted API keys.
```

**Step: REPO_ANALYST discovers**:
- `pyproject.toml` → dependencies
- `setup.py` or `requirements.txt` → project structure
- Git history → hotspot modules (e.g., auth, API routes)
- PR history → Python-specific guardrails

**Step: SECURITY_ENGINEER checks**:
- Sonar findings for Python (code smells, security hotspots)
- OWASP risks: A01 Broken Access Control (auth), A03 Injection (SQL), A07 Identification Failures

### Node.js / React Project

**Step: Customize copilot-instructions.md**

```markdown
## Workspace
Full-stack e-commerce platform (React frontend, Express backend).
Language stack: TypeScript, React 18, Express, Jest, PostgreSQL.

## General Coding Standards
- ESLint + Prettier; tsconfig strict mode.
- React hooks only (no class components).
- Component unit test coverage ≥ 80%; integration test for API endpoints.
- Security: no hardcoded API keys in .env files; use environment variables.
  - Flag XSS risks, CSRF token missing, insecure cookie handling.
```

**Step: REPO_ANALYST discovers**:
- `package.json` → dependencies, build scripts, test setup
- Git history → hotspot files (e.g., auth components, API integrations)
- PR history → JavaScript/TypeScript guardrails

**Step: SECURITY_ENGINEER checks**:
- Sonar findings for JavaScript/TypeScript
- OWASP risks: A01 (auth), A05 Security Misconfiguration (env vars), A09 Logging

### .NET / Azure Project

**Step: Customize copilot-instructions.md**

```markdown
## Workspace
Cloud-native microservices on Azure (C#/.NET 7, Azure Functions, CosmosDB).
Language stack: C#, .NET 7, xUnit, Azure SDK, Azure DevOps.

## General Coding Standards
- C# naming conventions: PascalCase for public, camelCase for private.
- Async/await patterns; avoid blocking calls.
- Unit test coverage ≥ 80%; integration test for API endpoints.
- Security: managed identities for Azure resources; no connection strings in code.
  - Flag hardcoded secrets, missing input validation, insecure deserialization.
```

**Step: REPO_ANALYST discovers**:
- `.sln`, `.csproj` files (currently not auto-discovered; see note below)
- Git history → hotspot classes
- PR history → C# guardrails

**⚠️ Note**: REPO_ANALYST currently doesn't auto-discover `.sln` or `.csproj`. Workaround:
- Manually create `ai-team/runtime/context/{project-name}/` folder
- REPO_ANALYST will then populate the base files
- Agents extend from there

---

## Advanced Customization

### Add Domain-Specific Security Rules

Edit `.github/copilot-instructions.md` under "General Coding Standards":

```markdown
## General Coding Standards
- [existing standards]
- Security: [your domain]
  - For medical devices: HIPAA compliance, secure BLE, encrypted patient data
  - For fintech: PCI-DSS, AML checks, encrypted transactions, audit logging
  - For open source: GPL/MIT compliance, no hardcoded third-party keys
```

**How SECURITY_ENGINEER uses this**: Reads `copilot-instructions.md` during context extension and applies these rules when reviewing planned changes.

### Add Language-Specific Test Frameworks

Edit SENIOR_QA_ARCHITECT prompt's context extension section (if you extend it):

```markdown
### Extend (context init)
- For Python: pytest + pytest-cov
- For Java: JUnit5 + Mockito
- For JavaScript: Jest + React Testing Library
- For Go: testing + testify
```

**How to extend**: Edit `ai-team/SENIOR_QA_ARCHITECT.prompt.md` line 21 to add your frameworks.

### Add Architecture Guidelines

Edit SENIOR_ARCHITECT prompt's context extension section:

```markdown
### Extend (context init)
- For monolith: module boundary rules, package structure
- For microservices: API contract rules, service discovery
- For event-driven: event schema rules, message queue patterns
- For serverless: cold start optimization, state management constraints
```

---

## Troubleshooting

### "test ai-team workflow" returns [HEALTH: FAIL]

**Cause 1**: MCP servers not configured

**Fix**:
```bash
cat .vscode/mcp.json
# Should show github and sonarqube entries
# If missing, add them (see Step 4 above)
```

**Cause 2**: Git history not available

**Fix**:
```bash
git log --oneline | head -5
# Should show recent commits
# If empty, commit some files to git
```

**Cause 3**: Copilot extension not active

**Fix**:
- Restart VS Code
- Install "GitHub Copilot" extension (if missing)

### Context files not created in ai-team/runtime/context/

**Cause**: Repo Analyst failed to discover projects

**Fix**:
```bash
# Check if project has at least one build config file:
find . -name "package.json" -o -name "build.gradle" -o -name "pom.xml" -o -name "pyproject.toml" | head -5

# If empty, create at least one:
echo '{"name": "my-project"}' > package.json
# or
echo 'apply plugin: "java"' > build.gradle
```

### "refresh ai-team context" completes but pr-guardrails.md is empty

**Cause**: GitHub MCP is unavailable

**Fix**:
- Check MCP status: `show ai-team context`
- If GitHub MCP shows ❌:
  - Restart VS Code
  - Verify GitHub Copilot extension is installed
  - Check `.vscode/mcp.json` has github entry

### SECURITY_ENGINEER produces "BLOCKED" status on every change

**Cause**: SonarQube is reporting critical issues

**Action**: This is expected. SECURITY_ENGINEER is correctly flagging issues.

**Next steps**:
1. Read SECURITY_ENGINEER's mitigation steps in the plan
2. Add mitigations to your code plan
3. Re-submit after addressing issues
4. SECURITY_ENGINEER will re-evaluate and may change to ✅ CLEAR or ⚠️ REVIEW REQUIRED

---

## Verification Checklist

After setup, verify all components are working:

```
[ ] 1. Folder structure created
    AGENTS.md + ai-team/ + .github/copilot-instructions.md + ai-team/runtime/context/

[ ] 2. Client instructions configured
    AGENTS.md contains exactly one AI Team managed block
    .github/copilot-instructions.md Workspace section describes your project

[ ] 3. MCP configured
    .vscode/mcp.json has GitHub MCP; optionally SonarQube MCP

[ ] 4. Self-test passes
    "test ai-team workflow" returns [HEALTH: PASS]

[ ] 5. Context initializes
    Describe any task; [CONTEXT: initializing] message appears

[ ] 6. Context files created
    ai-team/runtime/context/{project-name}/ has 8 files

[ ] 7. Parallel agents all active
    Parallel Agent Audit Table has 5 rows, all ✅

[ ] 8. Plan gate fires
    ⏸ PLAN GATE message appears; no code before approval

[ ] 9. Subsequent task is fast
    Second task loads context from cache (no re-init)
```

**All checks pass?** ✅ ai-team is ready for production use.

---

## Next Steps

1. **Document your guardrails** — Review `ai-team/runtime/context/{project}/base/pr-guardrails.md` to understand your team's conventions
2. **Customize security rules** — Edit SECURITY_ENGINEER context to add domain-specific risks (HIPAA, PCI-DSS, etc.)
3. **Train your team** — Share this SETUP_GUIDE with team members
4. **Run real tasks** — Use ai-team for bugs, features, and stories in your project
5. **Collect feedback** — After 2–4 weeks, gather team feedback on ai-team workflow and context usefulness

---

## Support

**For issues**:
- See `TESTING_CHECKLIST.md` — verify setup steps
- See `PORTABILITY_ANALYSIS.md` — check framework/language support
- Check `ai-team/TECH_LEAD.prompt.md` — understand workflow logic

**For improvements**:
- Customize agent prompts (all in `ai-team/*.prompt.md`)
- Add language/framework discovery patterns (REPO_ANALYST.prompt.md line 47–49)
- Extend context files per role (e.g., SENIOR_ARCHITECT.prompt.md context extension section)

---

**Version**: 3.0  
**Last tested on**: Android (Gradle/Kotlin), Python (FastAPI), Node.js (React/Express), Java (Spring)  
**Status**: Production-ready

**Questions?** See PORTABILITY_ANALYSIS.md or message your engineering lead.

