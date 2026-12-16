<!-- design-units:begin -->
<!-- Generated from the design layer by design-units. Do not edit between these markers: change the unit in its Typst source and regenerate. -->
<!-- prettier-ignore-start -->

## Design unit: Selection

Overview: Decides which tests run, from the map and the current fingerprints, and why.

Interface:

- Answer the tests to run, each with its reason, and the tests skipped.

Invariants:

- A test runs when it is new, was not passing, or entered a function whose fingerprint changed or that no longer exists.
- Every test runs when the map is absent or the environment changed.

Side effects: None

Verification: `python3 dev/scenarios.py` applies one kind of change at a time to the project in `scenarios/` and checks the tests that run, and the misses the design accepts.

Source: [docs/design/design.typ#unit-selection](../../../../docs/design/design.typ#unit-selection)

Full unit: `nix run .#design-gate-context -- docs/design --unit selection`

<!-- prettier-ignore-end -->
<!-- design-units:end -->
