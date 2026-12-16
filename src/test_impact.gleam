//// Runs the Gleam tests a change can reach.
////
////     gleam run -m test_impact                 # the selected tests
////     gleam run -m test_impact -- --full       # every test; rebuilds the map
////     gleam run -m test_impact -- --include ID # also run a test or module
////     gleam run -m test_impact -- why ID       # why a test would run
////
//// The map lives in `.test_impact/map` and the last run's report in
//// `.test_impact/report.json`.

import gleam/bool
import gleam/dict
import gleam/int
import gleam/io
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import test_impact/internal/build/fingerprint
import test_impact/internal/map/store
import test_impact/internal/map/test_map.{
  type RunResult, type TestId, type TestMap, Passed,
}
import test_impact/internal/run/runner
import test_impact/internal/select/selection.{
  type FullReason, type Plan, type Reason, Build, EnteredChanged,
  EnvironmentChanged, Named, NewTest, NoCounters, NoMap, NotPassing, Requested,
  RunAll, RunSome,
}

const map_path = ".test_impact/map"

const report_path = ".test_impact/report.json"

type Command {
  Run(full: Bool, include: List(String))
  Why(test_id: String)
}

pub fn main() -> Nil {
  case parse(arguments(), Run(full: False, include: [])) {
    Error(message) -> fail(message)
    Ok(command) ->
      case project_name(), build() {
        Error(Nil), _ -> fail("no project name in gleam.toml")
        _, Error(message) -> fail(message)
        Ok(project), Ok(Nil) -> execute(project, command)
      }
  }
}

fn parse(arguments: List(String), command: Command) -> Result(Command, String) {
  case arguments, command {
    [], _ -> Ok(command)
    ["--full", ..rest], Run(include:, ..) ->
      parse(rest, Run(full: True, include:))
    ["--include", name, ..rest], Run(full:, include:) ->
      parse(rest, Run(full:, include: [name, ..include]))
    ["why", id], Run(full: False, include: []) -> Ok(Why(id))
    [other, ..], _ -> Error("unexpected argument: " <> other)
  }
}

fn execute(project: String, command: Command) -> Nil {
  stop_application(project)
  let ebins = runner.ebins()
  let discovered = runner.discover()
  let counters = runner.counters_supported()
  let build =
    Build(
      environment: fingerprint.environment(ebins),
      fingerprints: fingerprint.fingerprints(ebins),
    )
  let map = store.read(map_path)
  case command {
    Why(id) -> explain(map, build, discovered, counters, id)
    Run(full:, include:) ->
      case resolve(include, discovered) {
        Error(name) -> fail("no test or test module named " <> name)
        Ok(named) -> {
          let plan = case full, counters {
            True, _ -> RunAll(Requested)
            False, False -> RunAll(NoCounters)
            False, True -> selection.plan(map, build, discovered, named)
          }
          run(project, plan, discovered, counters, map, build)
        }
      }
  }
}

/// Each name is a test id or a test module, whose every test it adds.
fn resolve(
  names: List(String),
  discovered: List(TestId),
) -> Result(List(TestId), String) {
  list.try_fold(names, [], fn(acc, name) {
    case
      list.filter(discovered, fn(id) {
        id == name || string.starts_with(id, name <> ":")
      })
    {
      [] -> Error(name)
      found -> Ok(list.append(acc, found))
    }
  })
}

fn run(
  project: String,
  plan: Plan,
  discovered: List(TestId),
  counters: Bool,
  map: Option(TestMap),
  build: selection.Build,
) -> Nil {
  let #(to_run, skipped) = case plan {
    RunAll(because) -> {
      io.println("test_impact: running every test: " <> full_reason(because))
      #(list.map(discovered, fn(id) { #(id, None) }), [])
    }
    RunSome(run:, skipped:) -> {
      io.println(
        "test_impact: running "
        <> int.to_string(list.length(run))
        <> " of "
        <> int.to_string(list.length(discovered))
        <> " tests",
      )
      #(list.map(run, fn(pair) { #(pair.0, Some(pair.1)) }), skipped)
    }
  }
  let retry = case plan {
    RunAll(..) -> False
    RunSome(..) -> True
  }
  case
    runner.run(
      project:,
      tests: list.map(to_run, fn(p) { p.0 }),
      counters:,
      retry:,
    )
  {
    Error(message) -> fail(message)
    Ok(results) -> {
      case counters {
        True ->
          case
            store.write(
              map_path,
              test_map.refresh(
                map,
                build.environment,
                build.fingerprints,
                discovered,
                results,
              ),
            )
          {
            Ok(Nil) -> Nil
            Error(why) ->
              io.println_error("test_impact: map not saved: " <> why)
          }
        False -> Nil
      }
      report(plan, to_run, skipped, results)
    }
  }
}

fn report(
  plan: Plan,
  to_run: List(#(TestId, Option(Reason))),
  skipped: List(TestId),
  results: List(RunResult),
) -> Nil {
  let outcomes =
    list.map(results, fn(r) { #(r.test_id, r.outcome) }) |> dict.from_list
  let ran =
    list.map(to_run, fn(pair) {
      let #(id, reason) = pair
      let outcome = case dict.get(outcomes, id) {
        Ok(Passed) -> "passed"
        _ -> "failed"
      }
      let why = case reason {
        Some(reason) -> describe(reason)
        None -> "full run"
      }
      #(id, why, outcome)
    })
  let failed = list.filter(ran, fn(r) { r.2 == "failed" })
  let full = case plan {
    RunAll(because) -> #(True, full_reason(because))
    RunSome(..) -> #(False, "")
  }
  // A full run lists only what failed; a selection lists each test and why.
  let listed = case full.0 {
    True -> failed
    False -> ran
  }
  list.each(listed, fn(r) {
    io.println("  " <> r.2 <> "  " <> r.0 <> "  (" <> r.1 <> ")")
  })
  let saved = case write_report(report_path, #(full.0, full.1, ran, skipped)) {
    Ok(Nil) -> "report in " <> report_path
    Error(why) -> "report not saved: " <> why
  }
  io.println(
    "test_impact: "
    <> int.to_string(list.length(ran) - list.length(failed))
    <> " passed, "
    <> int.to_string(list.length(failed))
    <> " failed, "
    <> int.to_string(list.length(skipped))
    <> case skipped {
      [] -> " skipped"
      _ -> " skipped (they entered no changed function)"
    }
    <> "; "
    <> saved,
  )
  case failed {
    [] -> Nil
    _ -> halt(1)
  }
}

fn explain(
  map: Option(TestMap),
  build: selection.Build,
  discovered: List(TestId),
  counters: Bool,
  id: TestId,
) -> Nil {
  use <- bool.lazy_guard(!list.contains(discovered, id), fn() {
    fail("no test named " <> id)
  })
  let plan = case counters {
    False -> RunAll(NoCounters)
    True -> selection.plan(map, build, [id], [])
  }
  case plan {
    RunAll(because) -> io.println(id <> " runs: " <> full_reason(because))
    RunSome(run: [#(_, reason)], ..) ->
      io.println(id <> " runs: " <> describe(reason))
    RunSome(..) ->
      io.println(id <> " is skipped: it entered no changed function")
  }
}

fn describe(reason: Reason) -> String {
  case reason {
    NewTest -> "new test"
    NotPassing -> "was not passing"
    EnteredChanged(function) -> "entered changed " <> function
    Named -> "included by name"
  }
}

fn full_reason(reason: FullReason) -> String {
  case reason {
    NoMap -> "no map yet"
    NoCounters -> "this VM has no JIT function counters; no map is recorded"
    EnvironmentChanged(what) -> what <> " changed"
    Requested -> "--full"
  }
}

fn fail(message: String) -> Nil {
  io.println_error("test_impact: " <> message)
  halt(2)
}

@external(erlang, "test_impact_ffi", "arguments")
fn arguments() -> List(String)

@external(erlang, "test_impact_ffi", "project_name")
fn project_name() -> Result(String, Nil)

@external(erlang, "test_impact_ffi", "build")
fn build() -> Result(Nil, String)

@external(erlang, "test_impact_ffi", "stop_application")
fn stop_application(project: String) -> Nil

@external(erlang, "test_impact_ffi", "write_report")
fn write_report(
  path: String,
  report: #(Bool, String, List(#(String, String, String)), List(String)),
) -> Result(Nil, String)

@external(erlang, "test_impact_ffi", "halt")
fn halt(code: Int) -> Nil
