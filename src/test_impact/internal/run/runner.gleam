//// Finds the project's tests as gleeunit does and runs them, each alone, in a
//// VM that counts which functions they entered.

import gleam/bool
import gleam/int
import gleam/io
import gleam/list
import gleam/result
import test_impact/internal/map/test_map.{
  type RunResult, type TestId, Failed, Passed,
}

/// The ebin directories of the build: the project, its tests and every
/// dependency.
@external(erlang, "test_impact_runner_ffi", "ebins")
pub fn ebins() -> List(String)

@external(erlang, "test_impact_runner_ffi", "discover")
pub fn discover() -> List(TestId)

/// Whether this VM has the JIT function counters the selection needs.
@external(erlang, "test_impact_runner_ffi", "counters_supported")
pub fn counters_supported() -> Bool

/// Runs the tests, then runs each one that failed again in a fresh VM,
/// because a selection puts tests next to neighbours they never had. The
/// second run's result stands.
pub fn run(
  project project: String,
  tests tests: List(TestId),
  counters counters: Bool,
) -> Result(List(RunResult), String) {
  use <- bool.guard(tests == [], Ok([]))
  use first <- result.try(run_child(project, ebins(), tests, counters))
  let failed =
    list.filter_map(first, fn(r) {
      case r.outcome {
        Failed -> Ok(r.test_id)
        Passed -> Error(Nil)
      }
    })
  case failed {
    [] -> Ok(first)
    _ -> {
      io.println(
        "test_impact: running "
        <> int.to_string(list.length(failed))
        <> " failed test(s) again, alone in a fresh VM",
      )
      use second <- result.map(run_child(project, ebins(), failed, counters))
      let passed = list.filter(first, fn(r) { r.outcome == Passed })
      list.append(passed, second)
    }
  }
}

@external(erlang, "test_impact_runner_ffi", "run_child")
fn run_child(
  project: String,
  ebins: List(String),
  tests: List(TestId),
  counters: Bool,
) -> Result(List(RunResult), String)
