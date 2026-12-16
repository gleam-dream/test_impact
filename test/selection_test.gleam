import gleam/dict
import gleam/option.{None, Some}
import test_impact/internal/map/test_map.{
  Entry, Environment, Failed, Passed, TestMap,
}
import test_impact/internal/select/selection.{
  Build, EnteredChanged, EnvironmentChanged, Named, NewTest, NoMap, NotPassing,
  RunAll, RunSome,
}

fn environment() {
  Environment(
    otp: "29",
    erts: "16.0",
    applications: dict.from_list([
      #("app", "a1"),
    ]),
  )
}

fn map() {
  TestMap(
    environment: environment(),
    fingerprints: dict.from_list([#("m:f/0", "f1"), #("m:g/0", "g1")]),
    tests: dict.from_list([
      #("t:uses_f_test", Entry(Passed, ["m:f/0"])),
      #("t:uses_g_test", Entry(Passed, ["m:g/0"])),
      #("t:was_failing_test", Entry(Failed, ["m:g/0"])),
    ]),
  )
}

fn build(fingerprints) {
  Build(environment: environment(), fingerprints: dict.from_list(fingerprints))
}

const discovered = ["t:uses_f_test", "t:uses_g_test", "t:was_failing_test"]

pub fn a_test_runs_when_a_function_it_entered_changed_test() {
  let assert RunSome(run:, skipped:) =
    selection.plan(
      Some(map()),
      build([#("m:f/0", "f2"), #("m:g/0", "g1")]),
      discovered,
      [],
    )
  assert run
    == [
      #("t:uses_f_test", EnteredChanged("m:f/0")),
      #("t:was_failing_test", NotPassing),
    ]
  assert skipped == ["t:uses_g_test"]
}

pub fn a_removed_function_counts_as_changed_test() {
  let assert RunSome(run:, ..) =
    selection.plan(Some(map()), build([#("m:g/0", "g1")]), discovered, [])
  assert run
    == [
      #("t:uses_f_test", EnteredChanged("m:f/0")),
      #("t:was_failing_test", NotPassing),
    ]
}

pub fn new_and_named_tests_run_test() {
  let assert RunSome(run:, skipped:) =
    selection.plan(
      Some(map()),
      build([#("m:f/0", "f1"), #("m:g/0", "g1")]),
      ["t:new_test", ..discovered],
      ["t:uses_g_test"],
    )
  assert run
    == [
      #("t:new_test", NewTest),
      #("t:uses_g_test", Named),
      #("t:was_failing_test", NotPassing),
    ]
  assert skipped == ["t:uses_f_test"]
}

pub fn no_map_runs_everything_test() {
  assert selection.plan(None, build([]), discovered, []) == RunAll(NoMap)
}

pub fn changed_configuration_runs_everything_test() {
  let changed =
    Build(
      environment: Environment(
        ..environment(),
        applications: dict.from_list([#("app", "a2")]),
      ),
      fingerprints: dict.new(),
    )
  assert selection.plan(Some(map()), changed, discovered, [])
    == RunAll(EnvironmentChanged("configuration of application app"))
}

pub fn refresh_replaces_what_ran_and_drops_what_left_test() {
  let refreshed =
    test_map.refresh(
      Some(map()),
      environment(),
      dict.from_list([#("m:f/0", "f2")]),
      ["t:uses_f_test", "t:uses_g_test"],
      [test_map.RunResult("t:uses_f_test", Failed, ["m:f/0", "m:g/0"])],
    )
  assert refreshed.tests
    == dict.from_list([
      #("t:uses_f_test", Entry(Failed, ["m:f/0", "m:g/0"])),
      #("t:uses_g_test", Entry(Passed, ["m:g/0"])),
    ])
  assert refreshed.fingerprints == dict.from_list([#("m:f/0", "f2")])
}
