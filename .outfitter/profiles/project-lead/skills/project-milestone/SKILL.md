---
name: project-milestone
description: Create or execute project milestones, including provider milestone setup, scoped requirements, launch artifacts, DeepPlan planning, KPI expectations, e2e tests, and rollout notes.
---

# Project milestone

## Capability

Start the `project_milestone` DeepWork job from the project-lead profile:

- Use workflow `create` when creating a new provider-backed milestone, milestone branch, worktree, milestone dossier, and DeepPlan implementation plan.
- Use workflow `execute` when coordinating implementation, validation, rollout readiness, and release handoff for an existing milestone.

## Rules

- The project-lead role is defined by the containing profile; do not restate or replace it here.
- The provider milestone identifier is the source of truth for the `M<n>` branch and worktree prefix.
- Milestone staging branches and worktrees use `milestone/<milestone_key>`.
- Scope requirements in and out before planning implementation.
- Require launch-planning artifacts: press release, internal FAQ, ASCII mockup or not-needed reason, expected KPI movement, e2e happy path, post-release test plan, feature flags, and rollout notes.
- Use DeepPlan to generate the implementation plan and store it inside `docs/milestones/<milestone_key>/plan.md`.
- Preserve default-branch cleanliness; milestone work belongs in the milestone branch/worktree.
- Do not create remote provider milestones, issues, or branches without explicit user approval.
- Do not generate target conformance reports.
