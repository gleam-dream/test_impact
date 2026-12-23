//// Finds the project's tests as gleeunit does and runs them in one EUnit run,
//// in a VM that counts which functions each one entered.

import gleam/bool
import gleam/dict.{type Dict}
import gleam/int
import gleam/io
import gleam/list
import gleam/result
import test_impact/internal/map/test_map.{type Entry, type TestId, Entry, Passed}

/// The ebin directories of the build: the project, its tests and every
/// dependency.
@external(erlang, "test_impact_runner_ffi", "ebins")
pub fn ebins() -> List(String)

@external(erlang, "test_impact_runner_ffi", "discover")
pub fn discover() -> List(TestId)

/// Whether this VM has the JIT function counters the selection needs.
@external(erlang, "test_impact_runner_ffi", "counters_supported")
pub fn counters_supported() -> Bool

/// Runs the tests. With `retry`, each one that failed runs again in a fresh
/// VM, because a selection puts tests next to neighbours they never had, and
/// the second run's result stands. A full run, the gate, retries nothing.
pub fn run(
  project project: String,
  tests tests: List(TestId),
  retry retry: Bool,
) -> Result(Dict(TestId, Entry), String) {
  use <- bool.guard(tests == [], Ok(dict.new()))
  use first <- result.try(run_child(project, tests))
  use <- bool.guard(!retry, Ok(first))
  let failed =
    list.filter(tests, fn(id) {
      case dict.get(first, id) {
        Ok(Entry(outcome: Passed, ..)) -> False
        _ -> True
      }
    })
  use <- bool.guard(failed == [], Ok(first))
  io.println(
    "test_impact: running "
    <> int.to_string(list.length(failed))
    <> " failed test(s) again, alone in a fresh VM",
  )
  use second <- result.map(run_child(project, failed))
  dict.merge(first, second)
}

@external(erlang, "test_impact_runner_ffi", "run_child")
fn run_child(
  project: String,
  tests: List(TestId),
) -> Result(Dict(TestId, Entry), String)
