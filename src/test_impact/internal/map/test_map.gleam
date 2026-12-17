//// The test map: what each test entered the last time it ran, and the
//// fingerprints and runtime environment of that build.

import gleam/dict.{type Dict}
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result

/// A function, named `module:function/arity`. Each module also has the key
/// `module:$module/0`, which stands for its attributes.
pub type FunctionKey =
  String

/// A test, named `module:function`.
pub type TestId =
  String

pub type Outcome {
  Passed
  Failed
}

/// What a test did the last time it ran.
pub type Entry {
  Entry(outcome: Outcome, entered: List(FunctionKey))
}

/// The runtime a map was recorded in. Selection is only valid inside the same
/// one.
pub type Environment {
  Environment(otp: String, erts: String, applications: Dict(String, String))
}

pub type TestMap {
  TestMap(
    environment: Environment,
    fingerprints: Dict(FunctionKey, String),
    tests: Dict(TestId, Entry),
  )
}

/// One test that just ran.
pub type RunResult {
  RunResult(test_id: TestId, outcome: Outcome, entered: List(FunctionKey))
}

/// The map after a run: the tests that ran take their new entries, tests that
/// no longer exist leave, and every other entry stays.
///
/// The map takes the current build's fingerprints whole. That is sound because
/// every test that entered a changed function was selected and ran, so no
/// remaining entry refers to a function whose code moved under it.
pub fn refresh(
  previous: Option(TestMap),
  environment: Environment,
  fingerprints: Dict(FunctionKey, String),
  discovered: List(TestId),
  results: List(RunResult),
) -> TestMap {
  let kept = case previous {
    None -> dict.new()
    Some(map) -> dict.take(map.tests, discovered)
  }
  let tests =
    list.fold(results, kept, fn(tests, result) {
      dict.insert(
        tests,
        result.test_id,
        Entry(outcome: result.outcome, entered: result.entered),
      )
    })
  TestMap(environment:, fingerprints:, tests:)
}

/// Why maps cannot be merged.
pub type MergeError {
  /// The maps were recorded from different builds or runtimes.
  OtherBuild
  /// A test is in more than one map.
  TestInTwo(TestId)
  NothingToMerge
}

/// One map holding the tests of all `parts`, which must come from the same
/// build: the same environment and the same fingerprints. The shards of one
/// run of every test each record such a part, of only their own tests.
pub fn merge(parts: List(TestMap)) -> Result(TestMap, MergeError) {
  case parts {
    [] -> Error(NothingToMerge)
    [first, ..rest] ->
      list.try_fold(rest, first, fn(merged, part) {
        use <- guard_same_build(merged, part)
        use tests <- result.map(
          dict.to_list(part.tests)
          |> list.try_fold(merged.tests, fn(tests, pair) {
            case dict.has_key(tests, pair.0) {
              True -> Error(TestInTwo(pair.0))
              False -> Ok(dict.insert(tests, pair.0, pair.1))
            }
          }),
        )
        TestMap(..merged, tests:)
      })
  }
}

fn guard_same_build(
  a: TestMap,
  b: TestMap,
  next: fn() -> Result(TestMap, MergeError),
) -> Result(TestMap, MergeError) {
  case a.environment == b.environment && a.fingerprints == b.fingerprints {
    True -> next()
    False -> Error(OtherBuild)
  }
}
