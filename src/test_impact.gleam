//// Runs the Gleam tests a change can reach.
////
////     gleam run -m test_impact                 # the selected tests
////     gleam run -m test_impact -- --full       # every test; rebuilds the map
////     gleam run -m test_impact -- --include ID # also run a test or module
////     gleam run -m test_impact -- --shard 2/4  # this runner's share of them
////     gleam run -m test_impact -- why ID       # why a test would run
////     gleam run -m test_impact -- merge PART.. # combine the shards' maps
////
//// The map lives in `.test_impact/map` and the last run's report in
//// `.test_impact/report.json`.

import gleam/bool
import gleam/dict.{type Dict}
import gleam/int
import gleam/io
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string
import test_impact/internal/build/fingerprint
import test_impact/internal/map/store
import test_impact/internal/map/test_map.{
  type Build, type Entry, type TestId, type TestMap, Entry, Passed,
}
import test_impact/internal/run/runner
import test_impact/internal/select/selection.{
  type FullReason, type Plan, type Reason, type Shard, EnteredChanged,
  EnvironmentChanged, Named, NewTest, NoCounters, NoMap, NotPassing, Requested,
  RunAll, RunSome, Shard,
}

const map_path = ".test_impact/map"

const report_path = ".test_impact/report.json"

type Command {
  Run(full: Bool, include: List(String), shard: Option(Shard))
  Why(test_id: String)
  Merge(parts: List(String))
}

/// The project as built, with what the last runs recorded.
type Project {
  Project(
    name: String,
    build: Build,
    map: Option(TestMap),
    discovered: List(TestId),
    /// Whether this VM can count the functions a test enters.
    counters: Bool,
  )
}

pub fn main() -> Nil {
  case parse(arguments(), Run(full: False, include: [], shard: None)) {
    Error(message) -> fail(message)
    Ok(Merge(parts)) -> merge(parts)
    Ok(Why(id)) -> with_project(explain(_, id))
    Ok(Run(full:, include:, shard:)) ->
      with_project(run(_, full, include, shard))
  }
}

fn with_project(next: fn(Project) -> Nil) -> Nil {
  case project_name(), build() {
    Error(Nil), _ -> fail("no project name in gleam.toml")
    _, Error(message) -> fail(message)
    Ok(name), Ok(Nil) -> {
      stop_application(name)
      next(Project(
        name:,
        build: fingerprint.build(runner.ebins()),
        map: store.read(map_path),
        discovered: runner.discover(),
        counters: runner.counters_supported(),
      ))
    }
  }
}

fn parse(arguments: List(String), command: Command) -> Result(Command, String) {
  case arguments, command {
    [], _ -> Ok(command)
    ["--full", ..rest], Run(..) as run -> parse(rest, Run(..run, full: True))
    ["--include", name, ..rest], Run(include:, ..) as run ->
      parse(rest, Run(..run, include: [name, ..include]))
    ["--shard", text, ..rest], Run(..) as run ->
      case parse_shard(text) {
        Ok(shard) -> parse(rest, Run(..run, shard: Some(shard)))
        Error(Nil) ->
          Error("--shard takes K/N with 1 <= K <= N, such as 2/4; got " <> text)
      }
    ["why", id], Run(full: False, include: [], shard: None) -> Ok(Why(id))
    ["merge", ..parts], Run(full: False, include: [], shard: None) ->
      Ok(Merge(parts))
    [other, ..], _ -> Error("unexpected argument: " <> other)
  }
}

fn parse_shard(text: String) -> Result(Shard, Nil) {
  use #(index, count) <- result.try(string.split_once(text, "/"))
  use index <- result.try(int.parse(index))
  use count <- result.try(int.parse(count))
  case 1 <= index && index <= count {
    True -> Ok(Shard(index:, count:))
    False -> Error(Nil)
  }
}

fn plan(project: Project, tests: List(TestId), named: List(TestId)) -> Plan {
  case project.counters {
    False -> RunAll(NoCounters)
    True -> selection.plan(project.map, project.build, tests, named)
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
  project: Project,
  full: Bool,
  include: List(String),
  shard: Option(Shard),
) -> Nil {
  case resolve(include, project.discovered) {
    Error(name) -> fail("no test or test module named " <> name)
    Ok(_) if full -> run_plan(project, RunAll(Requested), shard)
    Ok(named) ->
      run_plan(project, plan(project, project.discovered, named), shard)
  }
}

fn run_plan(project: Project, plan: Plan, shard: Option(Shard)) -> Nil {
  let #(planned, skipped, full_run, headline) = case plan {
    RunAll(because) -> #(
      list.map(project.discovered, fn(id) { #(id, "full run") }),
      [],
      Some(full_reason(because)),
      "every test: " <> full_reason(because),
    )
    RunSome(run:, skipped:) -> #(
      list.map(run, fn(pair) { #(pair.0, describe(pair.1)) }),
      skipped,
      None,
      int.to_string(list.length(run))
        <> " of "
        <> int.to_string(list.length(project.discovered))
        <> " tests",
    )
  }
  let #(to_run, elsewhere, share) = case shard {
    None -> #(planned, [], "")
    Some(Shard(index:, count:) as shard) -> {
      let #(to_run, elsewhere) = selection.shard(planned, shard)
      let share =
        " (shard "
        <> int.to_string(index)
        <> "/"
        <> int.to_string(count)
        <> ": "
        <> int.to_string(list.length(to_run))
        <> " here, "
        <> int.to_string(list.length(elsewhere))
        <> " in the other shards)"
      #(to_run, ids(elsewhere), share)
    }
  }
  io.println("test_impact: running " <> headline <> share)
  case
    runner.run(
      project: project.name,
      tests: ids(to_run),
      retry: option.is_none(full_run),
    )
  {
    Error(message) -> fail(message)
    Ok(results) -> {
      // The map takes the build's fingerprints whole. A shard of a
      // selection writes none: the other shards ran some of the tests that
      // entered a changed function. A shard of a run of every test writes
      // its own tests only, a part for `merge`; any other test it leaves out
      // counts as new.
      case shard, full_run {
        None, _ -> save(project, project.map, results)
        Some(_), Some(_) -> save(project, None, results)
        Some(_), None -> Nil
      }
      report(full_run, to_run, skipped, elsewhere, results)
    }
  }
}

fn ids(tests: List(#(TestId, String))) -> List(TestId) {
  list.map(tests, fn(pair) { pair.0 })
}

fn save(
  project: Project,
  previous: Option(TestMap),
  results: Dict(TestId, Entry),
) -> Nil {
  use <- bool.guard(!project.counters, Nil)
  let map =
    test_map.refresh(previous, project.build, project.discovered, results)
  case store.write(map_path, map) {
    Ok(Nil) -> Nil
    Error(why) -> io.println_error("test_impact: map not saved: " <> why)
  }
}

/// `full_run` is why every test ran, when it did. `to_run` pairs each test
/// with why it ran.
fn report(
  full_run: Option(String),
  to_run: List(#(TestId, String)),
  skipped: List(TestId),
  elsewhere: List(TestId),
  results: Dict(TestId, Entry),
) -> Nil {
  let ran =
    list.map(to_run, fn(pair) {
      let outcome = case dict.get(results, pair.0) {
        Ok(Entry(outcome: Passed, ..)) -> "passed"
        _ -> "failed"
      }
      #(pair.0, pair.1, outcome)
    })
  let failed = list.filter(ran, fn(r) { r.2 == "failed" })
  let listed = case full_run {
    Some(_) -> failed
    None -> ran
  }
  list.each(listed, fn(r) {
    io.println("  " <> r.2 <> "  " <> r.0 <> "  (" <> r.1 <> ")")
  })
  let saved = case
    write_report(report_path, #(
      option.is_some(full_run),
      option.unwrap(full_run, ""),
      ran,
      skipped,
      elsewhere,
    ))
  {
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
    <> case elsewhere {
      [] -> ""
      _ -> ", " <> int.to_string(list.length(elsewhere)) <> " in other shards"
    }
    <> "; "
    <> saved,
  )
  case failed {
    [] -> Nil
    _ -> halt(1)
  }
}

fn merge(paths: List(String)) -> Nil {
  let parts =
    list.try_map(paths, fn(path) {
      case store.read(path) {
        Some(part) -> Ok(part)
        None -> Error(path <> " is not a test_impact map of this version")
      }
    })
  let merged =
    result.try(parts, fn(parts) {
      test_map.merge(parts)
      |> result.map_error(fn(error) {
        case error {
          test_map.OtherBuild -> "the parts were recorded from different builds"
          test_map.TestInTwo(id) -> id <> " is in more than one part"
          test_map.NothingToMerge -> "merge takes the maps to combine"
        }
      })
    })
  case merged {
    Error(message) -> fail(message)
    Ok(map) ->
      case store.write(map_path, map) {
        Error(why) -> fail("map not saved: " <> why)
        Ok(Nil) ->
          io.println(
            "test_impact: merged "
            <> int.to_string(list.length(paths))
            <> " parts, "
            <> int.to_string(dict.size(map.tests))
            <> " tests, into "
            <> map_path,
          )
      }
  }
}

fn explain(project: Project, id: TestId) -> Nil {
  use <- bool.lazy_guard(!list.contains(project.discovered, id), fn() {
    fail("no test named " <> id)
  })
  case plan(project, [id], []) {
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
  report: #(
    Bool,
    String,
    List(#(String, String, String)),
    List(String),
    List(String),
  ),
) -> Result(Nil, String)

@external(erlang, "erlang", "halt")
fn halt(code: Int) -> Nil
