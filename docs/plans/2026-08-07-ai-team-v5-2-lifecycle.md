# AI Team 5.2 lifecycle implementation

## Goal

Ship a safe, understandable Codex-first lifecycle for creating, installing, inspecting, previewing, updating, and repairing AI Team projects. Preserve existing project-owned content and state, make stable releases verifiable, keep master preview-only, and retain compatibility with the current setup commands for one release cycle.

## Global constraints

- Target version is `5.2.0`; PowerShell 7.4+ and Git 2.40+ are the supported local floors.
- Remote stable packages are accepted only after `gh attestation verify` succeeds for repository `shivam-verma-philips-1/ai-team`, signer workflow `.github/workflows/ai-team-release.yml`, and the exact release tag ref. GitHub CLI 2.96+ is required for remote verification.
- Master is preview-only and can never be applied, including through force or compatibility flags.
- Offline packages require their attestation bundle and pass the same identity verification; unsigned offline install/update is blocked.
- Treat project install state and repository contents as untrusted. Use a hardcoded managed-path allowlist, containment and reparse-point checks before every filesystem operation, staged replacement, and rollback.
- Never overwrite project-owned content. Modify only declared managed files and marked blocks. Preserve runtime context/work/deployment/overrides, policies/templates/architecture/runbooks, gate state, MCP configuration/credentials, and all content outside managed instruction blocks.
- Marker replacement fails closed on malformed, duplicated, nested, or incomplete markers. Changed or new hooks require explicit approval before application.
- Pre-plan context may be written only to exact project-local ignored cache paths after ignore/link validation and credential redaction.
- Use test-driven development and run scoped review after every task, followed by final principal, security, and QA review.

### Task 1: Package trust and integrity foundation

- Add Pester tests first for package metadata, normalized manifest hashing, install-state distrust, path containment/reparse rejection, and attestation command construction.
- Add a versioned PowerShell module under `.ai-team/powershell/AITeam/` with private helpers for semantic versions, canonical line-ending hashes, managed-file inventory, safe path resolution, package validation, and release attestation verification.
- Add a package manifest declaring version, managed files, mutable/protected paths, managed text blocks, hooks, hashes, source identity, and minimum tools.
- Make manifest generation and Doctor use the same canonical hashing implementation, eliminating fresh-install false drift.
- Add a stable release workflow that builds a deterministic ZIP, emits its manifest and offline attestation bundle, and uses GitHub artifact attestations.
- Exit codes: 0 success/healthy, 1 fatal validation/deployment/rollback failure, 2 update available/preview changes/nonblocking warnings, 3 conflicts or missing hook consent.

### Task 2: Unified lifecycle module and CLI

- Add failing tests, then implement exported module commands and a thin `ai-team` launcher:
  - `ai-team new <path>` creates a new empty directory, runs `git init`, and installs AI Team; it rejects an existing non-empty non-Git directory and directs users to `install`.
  - `ai-team install <path>` installs into an existing Git workspace.
  - `ai-team status <path> [-Json]` reports installed/current/available versions, source channel, drift, conflicts, and health without mutation.
  - `ai-team update <path> [-Version x] [-WhatIf]` resolves only stable releases, verifies the package, previews changes, then applies safely.
  - `ai-team preview <path> -Channel Master` downloads and compares master without applying it.
  - `ai-team doctor <path> [-Strict]` verifies files, blocks, state, ignore policy, prerequisites, and drift.
  - `ai-team self-update` installs an exact verified module version into the current-user module path.
- Remote commands require the attestation tool floor; local status/doctor keep working without network or GitHub CLI.
- Provide structured result objects and JSON output suitable for automation without leaking credentials.

### Task 3: Safe deployment, refresh, and compatibility

- Add failing integration tests using temporary Git projects for fresh install, repeat install, update preview, unchanged update, managed drift, user-modified managed files, malformed markers, hook consent, rollback, symlinks/reparse points, and protected-state preservation.
- Implement a two-phase deployment: validate and stage outside replaced directories, write a journal and backup with user-only permissions and bounded retention, recheck containment/reparse state, then use atomic rename/replacement with rollback on failure.
- Store an untrusted local installation record containing installed version and last verified managed hashes; never use it to authorize paths or trust content.
- Preserve and merge only the AI Team blocks in `AGENTS.md`, `.github/copilot-instructions.md`, and `.gitignore`; never replace whole project-owned files.
- Require explicit hook approval for new/changed hooks and surface exit code 3 when absent.
- Copy all required runtime assets, including delivery gate state, MCP policy, and harness manifest, while preserving existing project-owned gate/context state on refresh.
- Turn `Setup-AITeam` and `New-AITeamProject` into one-release compatibility shims that import the exact verified module version and map legacy switches safely; remove any path-profile script execution and `ExecutionPolicy Bypass` behavior.

### Task 4: Codex workflow and project-state hardening

- Add contract tests, then update Codex activation docs and adapters so `AGENTS.md` remains the authoritative automatic pickup path and session hooks are explicitly best-effort.
- Make role prompts platform-neutral instead of describing every role as a GitHub Copilot agent.
- Add capacity-aware subagent batching so the workflow selects the smallest sufficient roster and does not assume all five specialists can run concurrently.
- Reconcile the pre-plan cache exception with the PLAN GATE: only exact ignored, non-linked runtime context/work paths may be initialized before approval; all product/project source mutations remain forbidden.
- Keep security participation mandatory and require it in the read-only live smoke test.
- Normalize all active workflow and adapter version declarations to 5.2.0.

### Task 5: Documentation, release readiness, and final compatibility

- Add tests for help/examples and repository integrity, then rewrite the primary README, setup guide, command reference, and runtime support matrix around `new`, `install`, `status`, `update`, `preview`, `doctor`, and `self-update`.
- Document automatic Codex pickup, real subagent support, capacity-aware behavior, the stable release trust model, master preview-only behavior, offline verification, protected files, hook consent, exit codes, recovery, and the one-release compatibility window.
- Add an operator migration guide from `Setup-AITeam -Force` and manual master pulls to the 5.2 commands.
- Run the full Pester and CI verification suites, isolated end-to-end new/install/update/rollback smoke tests, and a read-only Codex multi-agent smoke test with security participation.
- Complete whole-branch principal engineering, security, and QA reviews; fix every Critical/Important finding before publication.

## Acceptance criteria

- A new user can create an AI-ready Git workspace with one command and Codex automatically loads AI Team through `AGENTS.md`.
- An existing project can preview and apply a verified stable update without losing project-owned instructions, MCP configuration, context, gate state, architecture, overrides, or runbooks.
- Master and unsigned/offline-unverified packages cannot be applied.
- Doctor reports no manifest drift immediately after a clean install and returns deterministic documented exit codes.
- All repository tests, security gates, and end-to-end lifecycle scenarios pass before push.
