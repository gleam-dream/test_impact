# test_impact

Run only the Gleam tests a change can reach, and leave the full suite to run on
merge.

test_impact records which functions each test entered, using the BEAM's JIT
function counters, and fingerprints the compiled code of every function. On the
next run it compares the fingerprints with the current build and runs only the
tests that entered a function whose code changed, plus new and failing tests.

It is an accelerator for pull requests, not a gate. A test that depends on state
another test left behind, on a file read at runtime, on an environment variable
or on a program outside the BEAM can be skipped; the full run on merge catches
it.

## Requirements

- The Erlang target, on OTP 27 or later with the JIT. Elsewhere every test runs.
- Tests laid out for gleeunit: modules under `test/`, test functions ending in
  `_test`, EUnit generators ending in `_test_`.

## Install

```sh
gleam add --dev test_impact
echo .test_impact/ >> .gitignore
```

## Use

```sh
gleam run -m test_impact                        # the tests the change can reach
gleam run -m test_impact -- --full              # every test; rebuilds the map
gleam run -m test_impact -- --include my_test   # also run a module or a test
gleam run -m test_impact -- why my_test:a_test  # why a test would run
```

Run it where you run `gleam test`: the same shell, environment variables and
services. The first run has no map and runs everything. Every run ends with the
tests it ran and why, and writes the same to `.test_impact/report.json`.

A coding agent can read the report and add with `--include` the tests it
suspects the selection cannot see: one that reads rows another test wrote, a
data file, an environment variable.

## In CI

Keep `gleam test` as the check that gates a merge, in the merge queue or as the
required check. On the main branch, refresh the map with a full run and keep
it; on pull requests, run the selection from the newest map of main for fast
feedback. With GitHub Actions:

```yaml
# On push to main
- run: gleam run -m test_impact -- --full
- uses: actions/cache/save@v4
  with:
    path: .test_impact/map
    key: test-impact-${{ github.sha }}

# On pull requests
- uses: actions/cache/restore@v4
  with:
    path: .test_impact/map
    key: test-impact-${{ github.sha }}
    restore-keys: test-impact-
- run: gleam run -m test_impact
```

A pull request can read caches saved on the default branch, and the key prefix
restores the newest. The map is not tied to a commit: an older one only selects
more, because everything that changed since it was recorded counts as changed.

A full run reruns nothing, but it still runs each test alone, in an order of
its own. A test that passes only after another one, or only alone, can pass
there and fail under `gleam test`, which is why `gleam test` stays the gate.

## Design

The design, with its invariants and the misses it accepts, is in
[`docs/design/`](docs/design/design.typ).
