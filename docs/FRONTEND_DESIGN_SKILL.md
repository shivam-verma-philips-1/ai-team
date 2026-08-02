# AI Team Frontend Design Skill

**Version**: 4.3  
**Purpose**: Give the UI/UX specialist a deep, repeatable method for distinctive, high-quality frontend design decisions that are grounded in product context.

---

## Why This Skill Exists

Many AI-generated UIs collapse into reusable visual defaults that look polished but generic. This skill enforces an intentional design process so visual direction, interaction patterns, and copy are all selected for the actual product domain.

---

## Skill Activation

Activate this skill when:

- a story/task changes user-facing screens or components
- a redesign or frontend refresh is requested
- UI quality concerns mention "generic", "templated", or "not on-brand"
- new flows require error/empty/loading state design

Do not activate when no user-facing impact exists.

---

## Design Contract

### 1. Ground In Subject

Before proposing UI directions, explicitly define:

- subject domain (what this product is)
- audience (who uses it)
- single job of the page/flow

All major design choices must map back to these anchors.

### 2. Two-Pass Method

Pass 1: Design plan

- Palette: 4-6 named hex colors
- Type system: display/body/utility roles
- Layout concept: clear hierarchy model
- Signature element: one memorable idea tied to domain
- Hero thesis: first-screen message or interaction that signals the core value immediately

Pass 2: Self-critique

- Remove generic patterns that do not serve the brief
- Keep one bold signature; reduce surrounding noise
- Validate responsiveness, accessibility, and consistency
- Remove any structural or visual choice that exists only as decoration

### 2b. Anti-Default Calibration

Before implementation, check if the proposal accidentally matches generic AI-default patterns.

- If the brief does not require a common style, avoid default style reuse.
- If the brief explicitly requests a specific style, follow it exactly.
- Document one design decision that proves subject specificity.

### 3. Structure As Information

- Use numbering only when sequence matters
- Labels and dividers must communicate meaning
- Avoid decorative structure with no informational purpose
- Numbering patterns are valid only when sequence actually carries meaning

### 4. Motion With Purpose

- Use motion for hierarchy, feedback, and transitions
- Prefer one orchestrated moment over many effects
- Respect reduced-motion settings and keyboard accessibility

### 5. Writing In Interface

- Use active, direct, user-facing language
- Use sentence case and plain verbs
- Keep action names consistent across controls and confirmations
- Errors must explain what happened and what to do next
- Empty states must guide the next useful action
- Avoid apologetic or vague system language
- Each text element should do one job only

---

## Quality Bar

Frontend design proposals should meet all checks:

- Distinct from default AI visual tropes
- Consistent with product domain and audience
- Clear state behavior (loading, empty, error, success)
- Mobile responsive by default
- Accessible focus states and contrast-aware tokens
- Copy clarity and action consistency
- Hero section communicates a clear thesis (not generic ornament)
- One signature moment is present and justified
- Design choices remain specific to the product subject

---

## Output Template (UI/UX Agent)

1. Subject grounding (domain, audience, page/job)
2. Design direction (palette, type roles, layout, signature)
3. UX findings and risk areas
4. Content recommendations (labels/buttons/errors/empty states)
5. Accessibility and motion validation
6. Confidence score with rationale

---

## Implementation Notes

- This skill complements existing PLAN GATE and verification rules.
- Keep recommendations surgical when impact is small.
- For broad redesigns, request phased delivery with measurable acceptance criteria.

---

## Workflow Integration Notes

- Trigger owner: SENIOR_UI_UX_ENGINEER
- Supporting verifier: SENIOR_QA_ARCHITECT
- Activation signal in parallel analysis:
  - subject grounding present
  - two-pass plan and self-critique present
- PLAN GATE contract unchanged: this skill improves design quality but never bypasses approval.

### Verification Expectations

For UI-impact stories and tasks, include:

1. A subject-specific design rationale (not generic style reuse)
2. State behavior checks (loading, empty, error, success)
3. Accessibility checks (focus visibility, contrast, reduced motion)
4. Responsive checks for desktop and mobile
