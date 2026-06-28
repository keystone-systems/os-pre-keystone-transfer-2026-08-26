---
name: project-requirements
description: Write, review, and maintain project requirement files that define named-user value, mission KPI impact, verification paths, and DeepSchema/DeepReview compliance.
---

# Project requirements

## Capability

Use this skill when creating, editing, reviewing, or scoping files under `docs/requirements/`.

Requirements are customer-value contracts. They state who benefits, what observable outcome they get, which mission KPI or success criterion moves, and how the outcome will be verified. They are not implementation plans, data models, API designs, or task lists.

## Required shape

Each requirement file follows the `requirements_file` DeepSchema:

```markdown
# REQ-NNN: Area title

## Overview

Who this area serves and why it matters to the mission.

## Requirements

### REQ-NNN.M: Outcome-titled requirement
- **User:** the customer, operator, or persona who benefits
- **Job:** the need in the user's own words
- **Advances:** KPI-N — the mission KPI this moves, or `none — <reason>`
- **Requirement:** <subject> MUST/SHOULD <observable user-facing outcome>.
- **Verified by:** test | schema | review | spec | manual
```

## DeepSchema checks

The `requirements_file` DeepSchema applies to `docs/requirements/*REQ-*.md` and checks that:

- The document has `# REQ-NNN: Title`, `## Overview`, and `## Requirements` in order.
- Requirement sections use stable `### REQ-NNN.M:` IDs.
- Each active requirement includes `**User:**`, `**Advances:**`, and an RFC 2119 keyword such as `MUST` or `SHOULD`.
- Requirement IDs remain stable and the file number matches the heading and sections.
- Requirements name a real user, state observable value, cite KPI impact, avoid implementation mechanics, and are precise enough to verify.

## DeepReview checks

The root `.deepreview` requirements rules complement the DeepSchema:

- `requirements_directory_flat_layout` keeps `docs/requirements/` flat and enforces `[PREFIX-]REQ-NNN-topic.md` filenames.
- Governance baseline review requires at least one matching `docs/requirements/*REQ-*.md` file.
- Mission traceability and semantic review may check that cited KPIs exist in `docs/mission.md` and that requirements remain mission/customer-first.

## Rules

- Start from `docs/mission.md`; every requirement SHOULD advance a listed KPI or success criterion.
- Use `Advances: none — <reason>` only for genuine legal, security, platform, or similar obligations.
- Name a person or customer segment as the beneficiary. Do not use "the system", "the codebase", or "the team" as the user.
- State observable outcomes, not implementation mechanics. Put APIs, schemas, algorithms, and UI specifics in specs linked back to requirement IDs.
- Keep requirement IDs stable. Do not renumber or reuse IDs; retired requirements keep their number with a `REQUIREMENT REMOVED` placeholder.
- Before considering a requirement change complete, run or request DeepSchema validation and DeepReview coverage for the changed requirement files.
