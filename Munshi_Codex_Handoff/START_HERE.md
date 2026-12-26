# Munshi POS - Codex implementation handoff

Package baseline: 1.0 / 27 October 2026 (Asia/Karachi). Consolidates the approved v4.0 specification set.

This is a build brief, not an application, executable schema or production certificate. No prior conversation is required. Keep this folder's files together. The PDFs are supporting references; the Markdown documents below are the development source of truth.

## For Zohaib

1. Extract this ZIP into a new project folder. If using an existing repository, merge carefully; do not overwrite an existing AGENTS.md without reviewing it.
2. Open that folder in your coding environment and give Codex the prompt below.
3. Review only questions that affect business behaviour and the eventual real-device/pilot demonstration. Routine implementation should continue without repeated permission requests.

### Starting prompt

> Implement Munshi POS from this handoff. Read AGENTS.md first, then follow its reading order and PLAN.md. Begin with M0, inspect the environment, and complete the earliest unblocked milestone with its required tests. Make routine implementation choices independently. Do not guess unresolved financial policies: prepare a concrete example and ask one focused question only when necessary, while continuing independent work. Update STATUS.md and evidence after each milestone, then continue when its exit criteria pass. Do not deploy to a live shop or migrate real data without my explicit approval. Do not claim a test passed unless you ran it.

### Resume prompt

> Read AGENTS.md, STATUS.md and DECISIONS.md. Inspect the actual code and recent changes. Continue the earliest unfinished, unblocked milestone in PLAN.md. Preserve user work and update progress and test evidence before ending.

## Reading map

| File | Owner of information |
| --- | --- |
| [AGENTS.md](AGENTS.md) | Agent workflow, authority, autonomy and reporting |
| [SPEC.md](SPEC.md) | Approved business behaviour, scope and invariants |
| [DESIGN.md](DESIGN.md) | UI system, screen map and visual references |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Technical boundaries, durability and environment checks |
| [DATA_MODEL.md](DATA_MODEL.md) | Entity contracts, atomic posting and migration expectations |
| [ACCEPTANCE.md](ACCEPTANCE.md) | Independent expected results and release tests |
| [PLAN.md](PLAN.md) | Milestones, dependencies, exit criteria and human checkpoints |
| [DECISIONS.md](DECISIONS.md) | Resolved normalisations, open engineering contracts and policy questions |
| [STATUS.md](STATUS.md) | Honest starting state and resumable progress |
| [SOURCE_MAP.md](SOURCE_MAP.md) | Provenance, source versions and corrections made in consolidation |
| [fixtures/reference_cases.json](fixtures/reference_cases.json) | Integer-paisa examples for implementation tests |
| [fixtures/shop_day.json](fixtures/shop_day.json) | Ordered worked day, with state checkpoints |
| [tools/validate_handoff.py](tools/validate_handoff.py) | Package/fixture checks; NOT application tests |

## Reference checks included

Run from the extracted package root with Python 3:

```text
python tools/validate_handoff.py
```

On Windows where the launcher is available, `py -3 tools/validate_handoff.py` is equivalent. Python is only for this independent verification aid; Munshi's application remains Flutter/Dart with SQLite. The validator uses only Python's standard library. It checks links, manifest hashes, worked arithmetic and 7,140 allocation cases. Passing it does not satisfy any application milestone.

## Visual starting points

Open [references/07_Munshi_POS_Visual_Mockups.pdf](references/07_Munshi_POS_Visual_Mockups.pdf), especially pages 7-8 (billing), 17 (stock), 51-59 (Money/expiry/cash-only/dua). Selected PNG pages are included in `references/screens/` for tools that cannot inspect PDF pages. Read DESIGN.md before copying any mockup literally.

## Immediate next step

M0: inspect the environment, create the decision/fixture/schema foundation, reproduce and prevent known data-integrity failures, and resolve only blocking business questions. Do not begin by painting all screens or reusing the defective historical SQL.
