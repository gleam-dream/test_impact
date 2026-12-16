# Agent Instructions

`test_impact` runs only the Gleam tests a change can reach, so a pull request gets fast feedback while the full suite runs on merge. The design layer in `docs/design/` is the source of truth for behavior; `README.md` is the consumer entry point.

## Tooling

- `nix develop` (or direnv): dev shell with `gleam`, Erlang/OTP 29, `rebar3` and `lefthook`. Run every command from the package root, or prefix it with `nix develop --command`.
- `nix fmt`: formats the whole repository through treefmt.
- `lefthook install`: the pre-commit hook formats staged files, re-stages them and runs the design gate.

## Validation

- `sh dev/test`: build without warnings, `gleam test`, then `python3 dev/scenarios.py`, which edits a scratch copy of `scenarios/demo` one change at a time and checks what the tool selects. CI runs it, with `nix flake check` and the design gate.

## Releasing

- `nix run github:gleam-dream/.github#release -- <version>` opens the version-bump pull request from a clean, current `main`. It never tags and never publishes.
- After the merge, tag the merge commit `v<version>` and push the tag; the `Release` workflow uploads the package to Hex. Push a release tag only on an explicit request that names the version.

<!-- agent-skills:begin -->
<!-- framework-commit: bab776e550be8f10475b9f0d8e26aeab78099f2f origin: git@github.com:lostbean/skills.git -->

(machine-owned; do not edit inside this fence — re-run setup to refresh)

## Agent skills

**Design layer** — the design document is `docs/design/design.typ`, rendered to one `docs/design/design-layer.pdf`; `docs/design/CONTEXT.typ` defines the terms, and decisions are recorded in `docs/adr/`.

**Tracker** — local markdown under `issues/`: one directory per feature (`issues/<feature-slug>/`), the PRD at `issues/<feature-slug>/PRD.md`, issue files at `issues/<feature-slug>/issues/<NN>-<slug>.md` numbered from 01. Each issue file carries two header lines near the top — `Status: <state>`, `Category: <category>`. Conversation appends to the bottom of the file under a `## Comments` heading. Labels (canonical strings, adopted verbatim): states `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `in-progress`, `done`, `wontfix`; categories `bug`, `enhancement`.

**AI disclaimer** — AI-authored tracker comments start with `AI-assisted contribution.`

**Design gate** — `nix run .#design-gate-check -- docs/design .` checks render freshness, vocabulary coverage, cross-links and folder contracts (0 clean, 1 violation, 2 error). Rebuild the single design PDF with `nix run .#design-gate-render -- docs/design docs/design/design-layer.pdf`, and the folder contracts with `nix run .#design-gate-units -- docs/design .`. The gate comes from the pinned external design-layer input.

**Staleness** — reconcile design and system before relying on a layer that has fallen behind implementation.

<!-- agent-skills:end -->
