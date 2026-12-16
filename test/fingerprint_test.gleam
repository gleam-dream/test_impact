import gleam/dict
import test_impact/internal/build/fingerprint

@external(erlang, "test_impact_fixture_ffi", "compile")
fn compile(name: String, source: String) -> String

fn fingerprints_of(name, source) {
  fingerprint.fingerprints([compile(name, source)])
}

const original =
  "-module(fixture).
-export([f/1, g/0]).
f(X) -> lists:map(fun(Y) -> Y + X end, [1, 2]).
g() -> <<\"query one\">>.
"

pub fn moving_code_and_adding_a_lambda_elsewhere_change_nothing_test() {
  let before = fingerprints_of("before", original)
  let after =
    fingerprints_of(
      "after",
      "-module(fixture).
-export([f/1, g/0, h/0]).
h() -> fun() -> ok end.



f(X) -> lists:map(fun(Y) -> Y + X end, [1, 2]).
g() -> <<\"query one\">>.
",
    )
  assert dict.get(before, "fixture:f/1") == dict.get(after, "fixture:f/1")
  assert dict.get(before, "fixture:g/0") == dict.get(after, "fixture:g/0")
}

pub fn a_changed_literal_changes_the_function_test() {
  let before = fingerprints_of("literal_before", original)
  let after =
    fingerprints_of(
      "literal_after",
      "-module(fixture).
-export([f/1, g/0]).
f(X) -> lists:map(fun(Y) -> Y + X end, [1, 2]).
g() -> <<\"query two\">>.
",
    )
  assert dict.get(before, "fixture:f/1") == dict.get(after, "fixture:f/1")
  assert dict.get(before, "fixture:g/0") != dict.get(after, "fixture:g/0")
}
