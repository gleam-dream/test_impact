import gleam/dict
import test_impact/internal/map/test_map.{
  Build, Entry, Environment, Failed, NothingToMerge, OtherBuild, Passed,
  TestInTwo, TestMap,
}

fn part(tests) {
  TestMap(
    build: Build(
      environment: Environment("29", "16.0", dict.from_list([#("app", "h")])),
      fingerprints: dict.from_list([#("m:f/0", "f1"), #("m:g/0", "g1")]),
    ),
    tests: dict.from_list(tests),
  )
}

pub fn parts_of_one_build_merge_into_all_their_tests_test() {
  let a = part([#("a:x_test", Entry(Passed, ["m:f/0"]))])
  let b = part([#("b:y_test", Entry(Failed, ["m:g/0"]))])
  let empty = part([])
  assert test_map.merge([a, empty, b])
    == Ok(
      part([
        #("a:x_test", Entry(Passed, ["m:f/0"])),
        #("b:y_test", Entry(Failed, ["m:g/0"])),
      ]),
    )
}

pub fn parts_of_different_fingerprints_do_not_merge_test() {
  let a = part([#("a:x_test", Entry(Passed, ["m:f/0"]))])
  let b = part([#("b:y_test", Entry(Passed, []))])
  let fingerprints = dict.from_list([#("m:f/0", "f2"), #("m:g/0", "g1")])
  let b = TestMap(..b, build: Build(..b.build, fingerprints:))
  assert test_map.merge([a, b]) == Error(OtherBuild)
}

pub fn parts_of_different_environments_do_not_merge_test() {
  let a = part([])
  let environment = Environment("28", "15.0", dict.new())
  let b = TestMap(..a, build: Build(..a.build, environment:))
  assert test_map.merge([a, b]) == Error(OtherBuild)
}

pub fn a_test_in_two_parts_does_not_merge_test() {
  let a = part([#("a:x_test", Entry(Passed, []))])
  assert test_map.merge([a, a]) == Error(TestInTwo("a:x_test"))
}

pub fn no_parts_do_not_merge_test() {
  assert test_map.merge([]) == Error(NothingToMerge)
}
