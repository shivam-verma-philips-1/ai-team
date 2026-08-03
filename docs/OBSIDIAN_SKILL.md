# AI Team Obsidian Skill

**Version**: 4.4
**Source**: [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills)
**Purpose**: Enable the team to create, manage, and query structured knowledge bases in Obsidian Flavored Markdown format, including linked notes, database views, and clean web content extraction.

---

## Why This Skill Exists

Engineering teams generate large volumes of context — architecture decisions, runbooks, research notes, meeting summaries, and technical references. Obsidian provides a powerful linked-knowledge format that lets agents and team members navigate this context through wikilinks, embedded content, and structured views. This skill ensures documentation is created in a consistent, navigatable, and vault-compatible format rather than flat unlinked markdown.

---

## Skill Activation

Activate this skill when:

- Creating or updating technical documentation in an Obsidian vault
- Producing Architecture Decision Records (ADRs) with cross-linked context
- Managing a project knowledge base or runbook index
- Creating views/databases of notes (e.g., open issues, active projects, decision log)
- Extracting clean research content from web pages for the vault
- Working with `.md`, `.base`, or `.canvas` files in an Obsidian context
- User mentions: wikilinks, callouts, frontmatter, Obsidian notes, vault, bases, canvas

Do not activate when producing standalone code documentation files with no vault context.

---

## Sub-Skills

### 1. obsidian-markdown

Create and edit Obsidian Flavored Markdown (`.md`) files.

**Key patterns**:

```markdown
---
title: Architecture Decision: API Gateway
date: 2024-01-15
tags:
  - adr
  - architecture
status: accepted
---

# Title

![[Related Note]]              Embed linked note content
[[Note Name|Display Text]]     Wikilink with display text
[[Note Name#Heading]]          Link to specific heading

> [!important] Key Decision
> Use this callout for highlighted decisions.

> [!warning]- Collapsed warning
> Foldable callout (- collapsed, + expanded).
```

**Common callout types**: `note`, `tip`, `warning`, `info`, `example`, `quote`, `bug`, `danger`, `success`, `failure`, `question`, `abstract`, `todo`, `important`

**Workflow**:
1. Add frontmatter with `title`, `date`, `tags`, and relevant custom properties.
2. Write content using standard Markdown for structure.
3. Link related notes using `[[wikilinks]]` for vault-internal connections.
4. Add `> [!type]` callouts for highlighted information.
5. Embed content from related notes with `![[embed]]`.

### 2. obsidian-bases

Create database-style views (`.base` files) to surface and filter notes.

**Use for**: Creating tracking dashboards — open issues, active ADRs, team member pages, sprint boards.

```yaml
filters:
  and:
    - 'status == "active"'
    - not:
        - 'file.hasTag("archived")'
formulas:
  age_days: "file.mtime.diff(file.ctime, 'days')"
views:
  - type: table
    name: Active Decisions
    order:
      - file.name
      - status
      - date
      - formula.age_days
```

**Workflow**:
1. Create a `.base` file in the vault.
2. Define `filters` to select the note scope.
3. Define `formulas` for computed columns (optional).
4. Configure one or more `views` (`table`, `cards`, `list`).
5. Validate YAML syntax before saving.

### 3. json-canvas

Create visual diagrams (`.canvas` files) for architecture maps and dependency graphs.

**Use for**: Architecture diagrams, agent flow maps, component dependency graphs.

### 4. defuddle (Web Content Extraction)

Extract clean Markdown from web pages, removing clutter to save tokens.

```bash
# Extract page as Markdown
defuddle parse <url> --md

# Save to vault
defuddle parse <url> --md -o vault/research/topic.md
```

**Use when**: Adding external documentation, research, or reference material to the vault. Prefer over raw WebFetch for standard web pages — Defuddle removes navigation, ads, and clutter.

**Do not use** for URLs ending in `.md` — fetch those directly.

---

## Design Contract

### 1. Consistent Frontmatter

All vault notes must include at minimum:

```yaml
---
title: <descriptive title>
date: <ISO date>
tags:
  - <primary-category>
---
```

For ADRs and decisions, add: `status: proposed | accepted | deprecated | superseded`

### 2. Wikilink-First Linking

- Use `[[wikilinks]]` for all vault-internal links (Obsidian tracks renames automatically).
- Use `[text](url)` only for external URLs.
- Reference related notes, do not repeat content — embed with `![[note]]` instead.

### 3. Callout-Driven Highlights

Use callouts for important signals:

- `> [!important]` — decisions, constraints, key facts
- `> [!warning]` — risks, gotchas, deprecated paths
- `> [!tip]` — recommended approaches
- `> [!todo]` — outstanding actions

### 4. Base Views for Living Indexes

When a collection of notes grows beyond 5 entries, create a `.base` file as a living index rather than a manually-maintained list. This keeps the index always up to date.

---

## Quality Bar

Obsidian documents produced by this skill should meet:

- [ ] Valid frontmatter with `title`, `date`, `tags`
- [ ] Internal references use wikilinks, not relative paths
- [ ] Callouts used for critical information (not inline bold text alone)
- [ ] No orphaned notes — every new note is linked from at least one existing note
- [ ] Base view created for collections > 5 notes
- [ ] Content extracted from web via defuddle, not copy-pasted HTML

---

## Output Template (Documentation Agent or Senior Dev)

When producing Obsidian content:

1. Note type and vault path
2. Frontmatter properties chosen and reasoning
3. Links to related vault notes
4. Callout structure used
5. Any base views created or updated

---

## Workflow Integration Notes

- **Primary trigger owner**: REPO_ANALYST (knowledge context), SENIOR_DEV (implementation)
- **Activation signals**: wikilink mention, `.base` or `.canvas` file reference, vault documentation request, knowledge base management
- **PLAN GATE contract unchanged**: this skill improves documentation quality but never bypasses approval gates

### Verification Expectations

For documentation tasks using this skill:

1. Frontmatter is valid YAML and includes required properties
2. All internal links resolve to existing vault notes
3. Base view YAML is syntactically valid and renders in Obsidian
4. Defuddle-extracted content is clean and token-efficient
