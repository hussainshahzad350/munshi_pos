# Multi-Agent Team Kit

Start any task from mobile or desktop by invoking `project-manager` on a dedicated feature branch (never `main`); it reads [`PROJECT_CONTEXT.md`](../PROJECT_CONTEXT.md) and [`.agents/PROJECT_GUARDRAILS.md`](PROJECT_GUARDRAILS.md), splits work across specialists with strictly non-overlapping file ownership, enforces `PROTECTED_PATHS` and approval gates, runs the read-only `independent-verifier` before anything is considered done, and returns a concise mobile summary waiting for your approval before pushing.

## Agent Roster

| Agent | File | Role & Scope | Write Access |
| --- | --- | --- | --- |
| `project-manager` | [`.agents/agents/project-manager.md`](agents/project-manager.md) | Orchestrator: feature branches only, disjoint file ownership, approval gates, mandatory verifier run, concise mobile summary | Orchestration only |
| `ui-ux-worker` | [`.agents/agents/ui-ux-worker.md`](agents/ui-ux-worker.md) | UI/UX, reusable components, theme tokens, responsiveness, accessibility; no core logic, DB, or CI edits | Scoped UI files |
| `developer-worker` | [`.agents/agents/developer-worker.md`](agents/developer-worker.md) | Modularization, refactoring, dead-code cleanup, adapters, bug fixes, l10n; preserves behavior & protected paths | Scoped app/lib files |
| `tooling-ci-worker` | [`.agents/agents/tooling-ci-worker.md`](agents/tooling-ci-worker.md) | Test runners, OS/SDK fixes, linter/analyzer issues, repo hygiene, CI; no unapproved lockfile/snapshot overwrites or secrets | Scoped tooling/CI files |
| `independent-verifier` | [`.agents/agents/independent-verifier.md`](agents/independent-verifier.md) | Read-only QA & safety guard: audits `git status`/`git diff` vs. `PROTECTED_PATHS` and runs exact checks from `PROJECT_CONTEXT.md` | **Read-only (never edits)** |

## Shared Reference Files

- [`PROJECT_CONTEXT.md`](../PROJECT_CONTEXT.md) — Repository stack, architecture, key paths, coding conventions, exact commands, and `PROTECTED_PATHS`.
- [`.agents/PROJECT_GUARDRAILS.md`](PROJECT_GUARDRAILS.md) — Repository-specific `PROTECTED_PATHS`, hard coding rules, and manual approval gates.
