<!-- design-units:begin -->
<!-- Generated from the design layer by design-units. Do not edit between these markers: change the unit in its Typst source and regenerate. -->
<!-- prettier-ignore-start -->

## Design unit: Test map

Overview: The stored record of the last run of each test: the functions it entered with their fingerprints, and its outcome, together with the runtime environment it ran in.

Interface:

- Read the map, or answer that there is none usable.
- Replace the entries of the tests that just ran, keeping the rest.

Invariants:

- An entry is replaced only by a newer run of the same test.
- A map written by another OTP or ERTS release, or another format version, is treated as absent.

Side effects:

- Writes `.test_impact/` at the project root. A failed write leaves the previous map in place.

Verification: Round-trip and refresh tests.

Source: [docs/design/design.typ#unit-map](../../../../docs/design/design.typ#unit-map)

Full unit: `nix run .#design-gate-context -- docs/design --unit map`

<!-- prettier-ignore-end -->
<!-- design-units:end -->
