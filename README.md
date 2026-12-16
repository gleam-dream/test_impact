# test_impact

Run only the Gleam tests a change can reach, and leave the full suite to run on
merge.

test_impact records which functions each test entered, using the BEAM's JIT
function counters, and fingerprints the compiled code of every function. On the
next run it compares the fingerprints with the current build and runs only the
tests that entered a function whose code changed, plus new and failing tests.

It is an accelerator for pull requests, not a gate. A test that depends on state
another test left behind, on a file read at runtime, or on a program outside the
BEAM can be skipped; the full run on merge catches it.

The package is in development and not yet published. The design is in
[`docs/design/`](docs/design/design.typ).

## Requirements

- The Erlang target, on OTP 27 or later with the JIT.
- Tests laid out for gleeunit.
