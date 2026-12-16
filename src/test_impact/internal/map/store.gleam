//// Reads and writes the test map. On disk, function names are stored once
//// and each test refers to them by position.

import gleam/dict
import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode.{type Decoder}
import gleam/list
import gleam/option.{type Option}
import gleam/result
import test_impact/internal/map/test_map.{
  type Entry, type Environment, type Outcome, type TestMap, Entry, Environment,
  Failed, Passed, TestMap,
}

/// Bumped whenever the stored shape or the meaning of a fingerprint changes.
/// A map of another version is treated as absent.
const format_version = 1

/// The map at `path`, or `None` when there is none usable: missing,
/// unreadable, or written by another format version.
pub fn read(path: String) -> Option(TestMap) {
  read_term(path)
  |> result.try(fn(term) {
    decode.run(term, stored_decoder()) |> result.replace_error(Nil)
  })
  |> option.from_result
}

pub fn write(path: String, map: TestMap) -> Result(Nil, String) {
  let functions = dict.keys(map.fingerprints)
  let index =
    list.index_map(functions, fn(function, i) { #(function, i) })
    |> dict.from_list
  let tests =
    dict.to_list(map.tests)
    |> list.map(fn(pair) {
      let #(id, entry) = pair
      #(
        id,
        outcome_code(entry.outcome),
        list.filter_map(entry.entered, dict.get(index, _)),
      )
    })
  let fingerprints =
    list.map(functions, fn(f) {
      let assert Ok(fp) = dict.get(map.fingerprints, f)
      fp
    })
  write_term(path, #(
    "test_impact_map",
    format_version,
    environment_term(map.environment),
    functions,
    fingerprints,
    tests,
  ))
}

fn environment_term(environment: Environment) {
  #(environment.otp, environment.erts, dict.to_list(environment.applications))
}

fn outcome_code(outcome: Outcome) -> Int {
  case outcome {
    Passed -> 0
    Failed -> 1
  }
}

fn stored_decoder() -> Decoder(TestMap) {
  use tag <- decode.field(0, decode.string)
  use version <- decode.field(1, decode.int)
  case tag == "test_impact_map" && version == format_version {
    False -> decode.failure(empty(), "test_impact_map version 1")
    True -> {
      use environment <- decode.field(2, environment_decoder())
      use functions <- decode.field(3, decode.list(decode.string))
      use fingerprints <- decode.field(4, decode.list(decode.string))
      let by_position =
        list.index_map(functions, fn(f, i) { #(i, f) }) |> dict.from_list
      use tests <- decode.field(5, decode.list(entry_decoder(by_position)))
      decode.success(TestMap(
        environment:,
        fingerprints: dict.from_list(list.zip(functions, fingerprints)),
        tests: dict.from_list(tests),
      ))
    }
  }
}

fn entry_decoder(
  by_position: dict.Dict(Int, String),
) -> Decoder(#(String, Entry)) {
  use id <- decode.field(0, decode.string)
  use outcome <- decode.field(1, decode.int)
  use entered <- decode.field(2, decode.list(decode.int))
  let outcome = case outcome {
    0 -> Passed
    _ -> Failed
  }
  decode.success(#(
    id,
    Entry(outcome:, entered: list.filter_map(entered, dict.get(by_position, _))),
  ))
}

fn environment_decoder() -> Decoder(Environment) {
  use otp <- decode.field(0, decode.string)
  use erts <- decode.field(1, decode.string)
  use applications <- decode.field(
    2,
    decode.list({
      use name <- decode.field(0, decode.string)
      use hash <- decode.field(1, decode.string)
      decode.success(#(name, hash))
    }),
  )
  decode.success(Environment(
    otp:,
    erts:,
    applications: dict.from_list(applications),
  ))
}

fn empty() -> TestMap {
  TestMap(
    environment: Environment("", "", dict.new()),
    fingerprints: dict.new(),
    tests: dict.new(),
  )
}

@external(erlang, "test_impact_store_ffi", "read")
fn read_term(path: String) -> Result(Dynamic, Nil)

@external(erlang, "test_impact_store_ffi", "write")
fn write_term(path: String, term: a) -> Result(Nil, String)
