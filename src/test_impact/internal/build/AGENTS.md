<!-- design-units:begin -->
<!-- Generated from the design layer by design-units. Do not edit between these markers: change the unit in its Typst source and regenerate. -->
<!-- prettier-ignore-start -->

## Design unit: Fingerprints

Overview: Reads every compiled module of the build and gives each function a Fingerprint: a hash of its code that changes exactly when its behaviour can.

Interface:

- Fingerprint every function of the build, the project's dependencies and tests included.

Invariants:

- Rebuilding unchanged source never changes a fingerprint.
- An edit elsewhere in a module never changes the fingerprint of a function whose own code did not change: source positions and module-wide numbering are left out.
- Any change to a function's compiled code, a literal included, changes its fingerprint.

Side effects: None

Verification: Scenario tests: an inlined helper, a constant, a path dependency, an FFI function and generated SQL text each change the right fingerprint; a comment and an unrelated lambda change none.

Source: [docs/design/design.typ#unit-fingerprints](../../../../docs/design/design.typ#unit-fingerprints)

Full unit: `nix run .#design-gate-context -- docs/design --unit fingerprints`

<!-- prettier-ignore-end -->
<!-- design-units:end -->
