<!-- design-units:begin -->
<!-- Generated from the design layer by design-units. Do not edit between these markers: change the unit in its Typst source and regenerate. -->
<!-- prettier-ignore-start -->

## Design unit: Runner

Overview: Finds the project's tests as gleeunit does and runs each one alone in a VM started with the JIT function counters, recording its outcome and the functions it entered.

Interface:

- Discover tests: exported functions ending in `_test`, and EUnit generators ending in `_test_`, in every module under `test/`.
- Run a list of tests and answer, for each, its outcome and the functions it entered.

Invariants:

- Starts the project's OTP application before the tests, as `gleam test` does.
- A test's outcome matches what gleeunit would report for it alone, timeouts included.
- In a selection, a failing test is run once more in a fresh VM before it counts as failed, because a subset puts tests next to new neighbours. A full run reruns nothing.

Side effects:

- Whatever the tests themselves do. The runner adds no state of its own.

Verification: Scenario tests that compare its outcomes with gleeunit's on the same project.

Source: [docs/design/design.typ#unit-runner](../../../../docs/design/design.typ#unit-runner)

Full unit: `nix run .#design-gate-context -- docs/design --unit runner`

<!-- prettier-ignore-end -->
<!-- design-units:end -->
