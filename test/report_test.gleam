// A failed write must not leave an earlier run's report to pass for this one.

import gleeunit/should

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

@external(erlang, "test_impact_fixture_ffi", "unwritable_report")
fn unwritable_report(name: String) -> String

@external(erlang, "test_impact_fixture_ffi", "exists")
fn exists(path: String) -> Bool

pub fn failed_write_removes_the_earlier_report_test() {
  let path = unwritable_report("stale")
  write_report(path, #(False, "", [], [], []))
  |> should.be_error
  exists(path) |> should.be_false
}
