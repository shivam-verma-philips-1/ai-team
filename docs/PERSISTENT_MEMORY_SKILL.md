# AI Team Persistent Memory Skill

**Version**: 4.4
**Source**: [thedotmack/claude-mem](https://github.com/thedotmack/claude-mem)
**Purpose**: Compress and persist agent context across sessions using a layered memory retrieval pattern, so context accumulated in one session is automatically available to future sessions without manual re-initialization.

---

## Why This Skill Exists

The existing context system in ai-team initializes and caches per-project context files. However, session-level observations — tool outputs, intermediate findings, code discoveries, and agent reasoning — are discarded when a session ends. This skill extends the context system with a persistent memory layer that captures session observations, compresses them into summaries, and makes them searchable in future sessions. This reduces cold-start latency, prevents re-derivation of known facts, and gives agents richer background knowledge.

---

## Skill Activation

Activate this skill when:

- Starting a new session and needing to recover previous findings
- Context staleness warning fires (`last_updated > 7 days`)
- A session produced significant new findings that should persist
- Repeating work that was done in a prior session
- User mentions: "remember from last time", "what did we find before", "context from previous session", "pick up where we left off"
- Memory search is needed: "search past sessions for X"

Do not activate when the current context cache is fresh and the task is new.

---

## Memory Architecture

### Three-Layer Retrieval Pattern

Follows claude-mem's progressive disclosure model to minimize token cost:

```
Layer 1 — Index (low cost, ~50-100 tokens per result)
  └─ Search memory index: get compact result list with IDs

Layer 2 — Timeline (medium cost)
  └─ Fetch chronological context around specific IDs

Layer 3 — Full Detail (high cost, ~500-1000 tokens per result)
  └─ Retrieve full observation text only for filtered IDs
```

**Always start with Layer 1** (search index) before fetching full details. This achieves ~10x token savings by filtering before retrieval.

### Storage Structure

```
artifacts/memory/
├── sessions/
│   └── {session-id}/
│       ├── observations.jsonl      ← raw observations captured during session
│       └── summary.md              ← compressed session summary (written at close)
├── index.jsonl                     ← searchable index of all observations across sessions
└── meta.yaml                       ← memory system metadata
```

### Observation Types

| Type | When Captured | Example |
|------|---------------|---------|
| `tool_result` | After tool use | File read, grep result, test output |
| `finding` | Agent analysis output | Root cause, architecture insight |
| `decision` | Plan gate approval | Approved plan with rationale |
| `code_change` | Post-implementation | Files changed, methods modified |
| `error` | Failure or blocker | Test failure, blocked path |
| `context_note` | Manual annotation | Team guidance, known constraints |

---

## Design Contract

### 1. Observation Capture (Session End Hook)

At the end of each session, REPO_ANALYST compresses session output into:

```yaml
# artifacts/memory/sessions/{session-id}/summary.md
session_id: "<session-id>"
date: "<ISO-8601>"             # e.g. 2024-01-15T10:30:00Z
project: "<project-slug>"
branch: "<branch-name>"
work_type: "<work-type>"       # one of: bug, story, task, refactoring, hotfix
outcome: "<outcome>"           # one of: completed, blocked, in-progress
key_findings:
  - "<finding-1>"
  - "<finding-2>"
decisions_made:
  - "<approved-plan-summary>"
files_changed:
  "<file-path>": "<nature-of-change>"
open_questions:
  - "<unresolved-item>"
```

### 2. Memory Search Protocol (Session Start Hook)

When recovering prior context, follow the 3-layer workflow:

**Step 1** — Search index:

```
search(query="{current task keywords}", type="{work_type}", limit=10)
```

**Step 2** — Review index, identify relevant session IDs.

**Step 3** — Fetch full summary for relevant sessions only:

```
get_observations(ids=[{relevant-id-1}, {relevant-id-2}])
```

Inject retrieved context as background knowledge. Announce:

```
[MEMORY: loaded {N} prior sessions | most-recent: {date} | relevance: {score}]
```

### 3. Privacy Control

Use `<private>` blocks to exclude sensitive content from memory storage:

```
<private>
This content will not be captured in memory storage.
</private>
```

### 4. Memory Staleness

Memory index staleness is independent of context file staleness:

- Context cache (7-day threshold): architecture, codebase structure, PR guardrails
- Memory index (no expiry): session observations, decisions, findings

Both can be stale simultaneously; each requires its own refresh path.

---

## Integration with Existing Context System

This skill extends — not replaces — the existing `.ai-team/runtime/context/` system:

| System | Purpose | Lifecycle |
|--------|---------|-----------|
| `.ai-team/runtime/context/` | Codebase structure, architecture, PR guardrails | 7-day cache, project-scoped |
| `artifacts/memory/` | Session observations, decisions, agent findings | Persistent, session-scoped |

On context load:
1. Load `.ai-team/runtime/context/{project}/` (existing behavior — codebase knowledge)
2. Search `artifacts/memory/` index for relevant prior sessions (new behavior — session knowledge)
3. Inject both layers as background knowledge into dispatched agents

---

## Quality Bar

Memory skill usage should meet:

- [ ] Session summary written at session close (not mid-session)
- [ ] 3-layer retrieval pattern followed (search → timeline → detail)
- [ ] No full-detail fetch without prior index search
- [ ] Private content excluded with `<private>` blocks
- [ ] Loaded memory announced with `[MEMORY: ...]` header
- [ ] Memory results do not override current context — they augment it

---

## Runtime Implementation

This skill is runtime-backed by two deterministic PowerShell scripts — the design contract above is not aspirational, it is what these scripts implement.

### Write (Session End Hook)
```powershell
pwsh -File .ai-team/runtime/scripts/Write-SessionMemory.ps1 `
  -SessionId <id> -Project <slug> -Branch <branch> -WorkType <bug|story|task|refactoring|hotfix> `
  -Outcome <completed|blocked|in-progress> -KeyFindings <string[]> -DecisionsMade <string[]> `
  -OpenQuestions <string[]> -Owner <role> -Namespace <namespace>
```
- Strips `<private>...</private>` content and replaces it with `[REDACTED]` before anything is written to disk.
- Writes `artifacts/memory/sessions/{id}/summary.md` (YAML per the Design Contract) and an `observations.jsonl` stub.
- Appends one compact JSON line to `artifacts/memory/index.jsonl` carrying `namespace` and `owner` for ownership scoping.
- Creates/updates `artifacts/memory/meta.yaml` with `schema_version` and `updated_at_utc`.

### Search (Session Start Hook — Layer 1)
```powershell
pwsh -File .ai-team/runtime/scripts/Search-SessionMemory.ps1 -Query "<keywords>" -WorkType <work_type> -Limit 10
```
- Reads only `index.jsonl` (never the full `summary.md`) and returns a relevance-scored JSON array — this is the Layer 1 index step; fetch `summary.md` for the returned IDs only for Layer 2/3.

---

## Output Template (REPO_ANALYST at Session Start)

When recovering prior memory:

1. `[MEMORY: loaded {N} sessions | date-range: {oldest}…{newest}]`
2. Relevant prior findings summary (2-5 bullet points)
3. Prior decisions that constrain current work
4. Open questions from past sessions still unresolved
5. Confidence that prior context is applicable to current task (0.0–1.0)

---

## Workflow Integration Notes

- **Primary owner**: REPO_ANALYST (memory capture + retrieval)
- **Supporting role**: TECH_LEAD (memory injection into PLAN GATE)
- **Activation signals**: session start with prior history, context staleness, explicit "remember from last session" prompt
- **PLAN GATE contract unchanged**: memory context is background knowledge only; it does not substitute for fresh parallel analysis

### Verification Expectations

For tasks using the persistent memory skill:

1. Session summary written and indexed before session closes
2. Memory search announced with `[MEMORY: ...]` header in next session
3. Prior decisions surfaced and flagged if they conflict with current plan
4. Full-detail retrieval limited to filtered IDs (no bulk fetch)

