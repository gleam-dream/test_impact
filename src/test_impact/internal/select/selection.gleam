//// Which tests run, and why. Pure: the map, the current build and the
//// discovered tests in, a plan out.

import gleam/dict.{type Dict}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/result
import gleam/string
import test_impact/internal/map/test_map.{
  type Build, type Entry, type Environment, type FunctionKey, type TestId,
  type TestMap, Failed, Passed,
}

/// Why a selected test runs.
pub type Reason {
  /// The map has no entry for it.
  NewTest
  /// It did not pass the last time it ran.
  NotPassing
  /// It entered this function, whose compiled code changed or was removed.
  EnteredChanged(function: FunctionKey)
  /// The person or agent running the tool asked for it.
  Named
}

/// Why every test runs.
pub type FullReason {
  NoMap
  /// The VM has no JIT function counters, so nothing can be recorded.
  NoCounters
  EnvironmentChanged(what: String)
  Requested
}

pub type Plan {
  RunAll(because: FullReason)
  RunSome(run: List(#(TestId, Reason)), skipped: List(TestId))
}

/// Shard `index`, from 1, of `count`.
pub type Shard {
  Shard(index: Int, count: Int)
}

/// Plans a run. `named` holds tests the caller wants run whatever the map
/// says; they are among `discovered`.
pub fn plan(
  map: Option(TestMap),
  build: Build,
  discovered: List(TestId),
  named: List(TestId),
) -> Plan {
  case map {
    None -> RunAll(NoMap)
    Some(map) ->
      case environment_change(map.build.environment, build.environment) {
        Some(what) -> RunAll(EnvironmentChanged(what))
        None -> {
          let #(run, skipped) =
            list.fold(discovered, #([], []), fn(acc, id) {
              let #(run, skipped) = acc
              case reason(map, build, id, named) {
                Ok(reason) -> #([#(id, reason), ..run], skipped)
                Error(Nil) -> #(run, [id, ..skipped])
              }
            })
          RunSome(run: list.reverse(run), skipped: list.reverse(skipped))
        }
      }
  }
}

/// Why one test would run against this map, or `Error(Nil)` when it would be
/// skipped because it entered no changed function.
fn reason(
  map: TestMap,
  build: Build,
  id: TestId,
  named: List(TestId),
) -> Result(Reason, Nil) {
  case dict.get(map.tests, id) {
    Error(Nil) -> Ok(NewTest)
    Ok(entry) ->
      case entry.outcome {
        Failed -> Ok(NotPassing)
        Passed ->
          first_changed(entry, map.build.fingerprints, build.fingerprints)
          |> result.map(EnteredChanged)
          |> result.lazy_or(fn() {
            case list.contains(named, id) {
              True -> Ok(Named)
              False -> Error(Nil)
            }
          })
      }
  }
}

/// Splits `tests` into this shard's and the other shards', each in their order
/// in `tests`.
///
/// A test module's tests stay together in one shard, since a test can rely on
/// what an earlier one in its module left. The largest modules are placed
/// first, each on the shard holding the fewest tests so far, the lowest
/// numbered on a tie. The split depends only on `tests`, so every runner with
/// the same map and build computes the same shards.
pub fn shard(
  tests: List(#(TestId, a)),
  shard: Shard,
) -> #(List(#(TestId, a)), List(#(TestId, a))) {
  let #(owners, _) =
    list.fold(tests, dict.new(), fn(sizes, item) {
      add(sizes, module(item.0), 1)
    })
    |> dict.to_list
    |> list.sort(fn(a, b) {
      int.compare(b.1, a.1)
      |> order.break_tie(string.compare(a.0, b.0))
    })
    |> list.fold(#(dict.new(), dict.new()), fn(acc, group) {
      let #(owners, loads) = acc
      let #(module, size) = group
      let load = fn(k) { dict.get(loads, k) |> result.unwrap(0) }
      let lightest =
        int.range(from: 2, to: shard.count + 1, with: 1, run: fn(best, k) {
          case load(k) < load(best) {
            True -> k
            False -> best
          }
        })
      #(dict.insert(owners, module, lightest), add(loads, lightest, size))
    })
  list.partition(tests, fn(item) {
    dict.get(owners, module(item.0)) == Ok(shard.index)
  })
}

fn add(counts: Dict(k, Int), key: k, n: Int) -> Dict(k, Int) {
  dict.upsert(counts, key, fn(count) { option.unwrap(count, 0) + n })
}

fn module(id: TestId) -> String {
  case string.split_once(id, ":") {
    Ok(#(module, _)) -> module
    Error(Nil) -> id
  }
}

fn first_changed(
  entry: Entry,
  then: Dict(FunctionKey, String),
  now: Dict(FunctionKey, String),
) -> Result(FunctionKey, Nil) {
  list.find(entry.entered, fn(function) {
    case dict.get(then, function), dict.get(now, function) {
      Ok(before), Ok(after) -> before != after
      _, _ -> True
    }
  })
}

fn environment_change(then: Environment, now: Environment) -> Option(String) {
  case then.otp == now.otp, then.erts == now.erts {
    False, _ -> Some("OTP release " <> then.otp <> " -> " <> now.otp)
    _, False -> Some("ERTS " <> then.erts <> " -> " <> now.erts)
    True, True ->
      case changed_application(then.applications, now.applications) {
        Ok(app) -> Some("configuration of application " <> app)
        Error(Nil) -> None
      }
  }
}

fn changed_application(
  then: Dict(String, String),
  now: Dict(String, String),
) -> Result(String, Nil) {
  dict.keys(dict.merge(then, now))
  |> list.sort(by: string.compare)
  |> list.find(fn(app) { dict.get(then, app) != dict.get(now, app) })
}
