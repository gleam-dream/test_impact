<!-- design-units:begin -->
<!-- Generated from the design layer by design-units. Do not edit between these markers: change the unit in its Typst source and regenerate. -->
<!-- prettier-ignore-start -->

## Design unit: Runner

Overview: Finds the project's tests as gleeunit does and runs them in one EUnit run, in a VM started with the JIT function counters, recording each test's outcome and the functions it entered.

Interface:

- Discover tests: exported functions ending in `_test`, and EUnit generators ending in `_test_`, in every module under `test/`.
- Run a list of tests and answer, for each, its outcome and the functions it entered.

Invariants:

- Starts the project's OTP application before the tests, as `gleam test` does.
- The tests share one test process, as under `gleam test`: a process a test starts linked to itself outlives that test, and a later test can use it.
- A test's outcome matches what gleeunit reports for it in the same run, timeouts included. A timeout ends the shared test process; the tests after it run on in a new one, where gleeunit would cancel them.
- In a selection, a failing test is run once more in a fresh VM before it counts as failed, because a subset puts tests next to new neighbours. A full run reruns nothing.

Side effects:

- Whatever the tests themselves do. The runner adds no state of its own.

Verification: Scenario tests that compare its outcomes with gleeunit's on the same project.

Source: [docs/design/design.typ#unit-runner](../../../../docs/design/design.typ#unit-runner)

Full unit: `nix run .#design-gate-context -- docs/design --unit runner`

<!-- prettier-ignore-end -->
<!-- design-units:end -->
