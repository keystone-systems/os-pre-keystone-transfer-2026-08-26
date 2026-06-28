# Project KPI Step Instructions

The executable instructions are inline in `job.yml`; this companion file expands the step guidance for reviewer and maintainer readability.

## Shared Completion Standard

A step is complete only when its declared outputs are written and the work summary names unresolved questions. When user input is needed, **ask structured questions** instead of guessing. KPI claims must distinguish measured truth, planned instrumentation, assumptions, and product judgment.

## Workflow: `create`

### Step: `inspect_kpi_context`

Purpose: resolve the target repo, inspect existing mission/KPI artifacts, verify DeepSchema coverage, and choose the KPI ID.

Actions:
- Resolve `target_repo` or use the current directory.
- Inspect `docs/mission.md`, `docs/kpis/`, `.deepwork/schemas/`, and `.deepreview`.
- Confirm the mission and KPI dossier paths are covered by KPI DeepSchema before drafting.
- If coverage is missing, stop or add/request coverage before writing KPI content.
- Pick the next unused KPI ID unless the user supplied one.

Output example for `validation_evidence`:

```md
# Project KPI Creation Evidence

## Target repo
/path/to/repo

## Existing KPI IDs
- KPI-1
- KPI-2

## DeepSchema coverage
- mission: covered by .deepwork/schemas/mission/deepschema.yml
- KPI dossier: covered by .deepwork/schemas/kpi_evidence/deepschema.yml

## Selected KPI ID
KPI-3

## Open questions
- none
```

Quality criteria:
- DeepSchema coverage is verified before drafting.
- Existing KPI IDs are not renumbered or reused.
- Potential duplicate/overlapping KPIs are identified.

### Step: `define_measurement_contract`

Purpose: establish the KPI's measurable contract before editing mission or KPI files.

Actions:
- **Ask structured questions** for missing population, calculation, source, baseline, target, owner, cadence, observability, assumptions, or confidence.
- If the source or population is not observable, ask whether to redefine around observable artifacts, label planned instrumentation, or defer creation.
- Record answers and unresolved gaps in `validation_evidence`.

Output example:

```md
## Measurement contract for KPI-3

- Population: [what is counted]
- Calculation: [numerator / denominator or count]
- Source: planned [system/report], not current truth
- Baseline: unknown until [trigger/date]
- Target: [target] by [horizon]
- Rationale: [why target is useful/plausible]
- Owner: @owner
- Cadence: monthly
- Confidence: low until first measurement
- User answers: [verbatim summary]
```

Quality criteria:
- No unobservable KPI is treated as current truth.
- Missing core measurement facts are asked about, not invented.
- Planned instrumentation has an owner and trigger/date.

### Step: `draft_kpi_artifacts`

Purpose: create the KPI evidence dossier and update the mission document.

Actions:
- Write `docs/kpis/<kpi_id>.md` with Definition, Source of truth, Baseline evidence, Target rationale, Review cadence, and Change history.
- Update `docs/mission.md` to include the KPI in success statements and/or KPI table as appropriate.
- Keep KPI IDs stable and avoid renumbering.

KPI dossier template:

```md
# KPI-N: [Title]

## Definition
[Population, numerator/denominator, calculation, confidence, observability]

## Source of truth
- Source: [existing or planned source]
- Status: [existing | planned]
- Access: [how reviewer can inspect]
- Refresh: [cadence]
- Owner: [owner]

## Baseline evidence
- Baseline: [value or unknown]
- Date/Window: [date/window or trigger]
- Confidence: [confidence]
- Instrumentation plan: [plan or none - baseline measured]

## Target rationale
- Target: [target]
- Horizon: [time horizon]
- Rationale: [evidence/product judgment]

## Review cadence
- Cadence: [cadence]
- Owner: [owner]

## Change history
- YYYY-MM-DD: Created KPI; reviewer/owner: [owner]; semantics changed: yes.
```

Quality criteria:
- Dossier is complete and truth-grounded.
- Mission references are consistent with the dossier.
- Planned sources and unknown baselines are labeled honestly.

### Step: `run_kpi_review`

Purpose: run the dedicated `review` workflow and use its traceability report before updating references.

Actions:
- Start or inline the `project_kpi` job's `review` workflow for the same target repo.
- Confirm it writes `.deepwork/tmp/project-kpi-traceability.md`.
- Use `.deepwork/tmp/project-kpi-traceability.md` as `traceability_report`.
- Do not write traceability output into `docs/kpis/`; it is temporary workflow evidence for now.

Quality criteria:
- The dedicated `review` workflow is used or followed inline.
- The traceability report path is `.deepwork/tmp/project-kpi-traceability.md`.
- The report covers all current KPIs, not only the changed KPI.

### Step: `update_creation_references`

Purpose: update repository references after creating a KPI.

Actions:
- Search mission docs, KPI docs, milestone dossiers, requirements, README files, project-lead examples, and traceability gaps from `review_current_kpi_traceability`.
- Update committed repo files that should reference the new KPI.
- Do not rewrite history or claim external references were updated without evidence.
- Write `docs/kpis/<kpi_id>-reference-update.md`.

Reference report template:

```md
# KPI-N Reference Update

## Searched patterns
- KPI-N
- [KPI title]
- docs/kpis/KPI-N.md

## Files updated
- docs/mission.md — added KPI table row

## Files checked but unchanged
- README.md — no KPI index present

## External references
- GitHub PRs/issues: not rewritten; follow-up only if needed

## Residual risks
- [known limitations]
```

Quality criteria:
- Internal references are best-effort searched and documented.
- External systems are documented as follow-up unless actually updated with approval.

### Step: `validate_created_kpi`

Purpose: run final validation for the newly created KPI.

Actions:
- Run available deterministic validation for mission and KPI files.
- Preview or run DeepReview for mission, KPI dossier, traceability report, and reference report.
- Append commands, outputs, review IDs or prompt paths, unresolved risks, and final recommendation to `validation_evidence`.

Quality criteria:
- DeepSchema/DeepReview validation is recorded.
- Remaining risks are explicit.
- The workflow does not pass a KPI with unresolved truth-grounding gaps unless those gaps are intentionally labeled planned.

## Workflow: `review`

### Step: `review_traceability`

Purpose: read-only review of current project KPIs for traceability to implementation, instrumentation, and e2e/integration tests.

Actions:
- Resolve `target_repo` or use the current directory.
- Inventory every KPI in `docs/mission.md` and `docs/kpis/KPI-*.md`.
- Use grep or ripgrep for every KPI ID and title.
- Search source, scripts, tests, e2e, integration, .github workflows, profile jobs, milestone dossiers, and docs.
- Record implementation/instrumentation references for KPI sources such as scans, API reads, registry jobs, reports, or acceptance tests.
- Record e2e/integration/acceptance tests when they exist.
- Mark missing traceability as acceptable only when the KPI dossier explicitly says implementation is planned/future instrumentation.
- Write `.deepwork/tmp/project-kpi-traceability.md`.

Traceability report template:

```md
# KPI Traceability Review

## Commands
- rg "KPI-1|KPI-2|KPI-4" .
- rg "first-run|star-status|success story registry" src scripts tests e2e integration .github docs

## KPI inventory
- KPI-1: [title]
- KPI-2: [title]

## Traceability matrix
| KPI | Mission row | Dossier | Implementation/instrumentation | E2E/integration tests | Gaps |
|-----|-------------|---------|--------------------------------|-----------------------|------|
| KPI-1 | docs/mission.md | docs/kpis/KPI-1.md | [paths or planned] | [paths or missing] | [gap] |

## Acceptable planned gaps
- KPI-4 registry is planned; no implementation expected yet.

## Findings
- [stale reference or missing test]
```

Quality criteria:
- The workflow is read-only for KPI source artifacts.
- Every current KPI is included.
- Search commands/patterns are recorded.
- Implementation and e2e/integration test traceability are checked and gaps are classified.
- The report path is `.deepwork/tmp/project-kpi-traceability.md`.

## Workflow: `amend`

### Step: `inspect_existing_kpi`

Purpose: determine whether amendment is necessary without editing files.

Actions:
- Locate existing KPI dossier, mission references, and repo references.
- Classify the requested change as semantic amendment or non-semantic cleanup.
- Identify safer alternatives: add evidence, create successor KPI, leave unchanged, or amend in place.
- Write initial `reference_update_report` with references found.

Quality criteria:
- No KPI artifacts are edited in this step.
- The amendment risk is explained clearly.

### Step: `confirm_amendment`

Purpose: obtain explicit user authorization before amending KPI semantics.

Actions:
- **Ask structured questions** that explain amendment risk.
- Tell the user amendments are typically discouraged because old committed files, GitHub PRs/issues, dashboards, or external systems may preserve old semantics.
- Ask for explicit confirmation to amend in place.
- If confirmation is not explicit, stop and recommend a safer alternative.

Confirmation output example:

```md
User explicitly confirmed: "Yes, amend KPI-2 in place and update repo references best-effort."
```

Quality criteria:
- Semantic amendment never proceeds without explicit confirmation.
- External reference limitations are disclosed before confirmation.

### Step: `amend_kpi_artifacts`

Purpose: amend the KPI dossier and mission references after confirmation.

Actions:
- Apply only the confirmed amendment.
- Preserve KPI ID unless the user chose successor-KPI handling.
- Update Change history with date, reason, owner/reviewer, confirmation pointer, and whether semantics changed.
- Maintain truth-grounding rigor.

Quality criteria:
- Confirmation is reflected in the change record or validation evidence.
- Updated KPI remains measurable and honest about sources/baselines.

### Step: `run_kpi_review`

Purpose: run the dedicated `review` workflow after amendment and use its traceability report before updating references.

Actions:
- Start or inline the `project_kpi` job's `review` workflow for the same target repo.
- Confirm it writes `.deepwork/tmp/project-kpi-traceability.md`.
- Use `.deepwork/tmp/project-kpi-traceability.md` as `traceability_report`.
- Do not write traceability output into `docs/kpis/`; it is temporary workflow evidence for now.
- Use any stale references or traceability gaps found by the report to guide amendment reference updates.

Quality criteria:
- The dedicated `review` workflow is used or followed inline.
- The traceability report path is `.deepwork/tmp/project-kpi-traceability.md`.
- The report covers all current KPIs, not only the amended KPI.

### Step: `update_amendment_references`

Purpose: perform best-effort reference updates for an amended KPI.

Actions:
- Search for KPI ID, old title, old definition, old source, old target, traceability gaps, and related terminology.
- Update committed repo files that should follow the amendment.
- Do not rewrite git history.
- Document old GitHub PRs/issues and other external services as follow-up unless actually updated with approved tools.

Quality criteria:
- Search patterns and changed files are documented.
- External references are not overclaimed.
- Residual risks are explicit.

### Step: `validate_amended_kpi`

Purpose: validate amended KPI artifacts and reference updates.

Actions:
- Run available deterministic checks.
- Preview or run DeepReview for changed KPI files, the traceability report, and the reference update report.
- Write `.deepwork/tmp/project-kpi-amend-validation.md` with commands, review results, explicit confirmation, traceability summary, reference summary, external follow-up, and unresolved risks.

Validation evidence template:

```md
# Project KPI Amendment Validation

## Confirmation
[verbatim confirmation]

## Commands
- [command]: PASS/FAIL

## DeepReview
- [review id or prompt path]

## Reference updates
- Updated: [files]
- External follow-up: [services/links]

## Remaining risks
- [risks]
```

Quality criteria:
- Explicit confirmation is included.
- DeepSchema/DeepReview validation is recorded.
- Best-effort reference update limitations are visible to the user.
