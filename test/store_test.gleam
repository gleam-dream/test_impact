import gleam/dict
import gleam/option.{None, Some}
import test_impact/internal/map/store
import test_impact/internal/map/test_map.{
  Build, Entry, Environment, Failed, Passed, TestMap,
}

const path = "build/test_impact_fixtures/store/map"

pub fn a_written_map_reads_back_test() {
  let map =
    TestMap(
      build: Build(
        environment: Environment("29", "16.0", dict.from_list([#("app", "h")])),
        fingerprints: dict.from_list([#("m:f/0", "f1"), #("m:g/0", "g1")]),
      ),
      tests: dict.from_list([
        #("t:a_test", Entry(Passed, ["m:f/0", "m:g/0"])),
        #("t:b_test", Entry(Failed, [])),
      ]),
    )
  let assert Ok(Nil) = store.write(path, map)
  assert store.read(path) == Some(map)
}

pub fn a_missing_map_is_absent_test() {
  assert store.read("build/test_impact_fixtures/store/nothing") == None
}
