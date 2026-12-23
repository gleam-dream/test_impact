//// Fingerprints of the compiled code in the build, and the runtime it runs
//// in.

import gleam/dict.{type Dict}
import test_impact/internal/map/test_map.{
  type Build, type Environment, type FunctionKey, Build,
}

/// The build in the given ebin directories.
pub fn build(ebins: List(String)) -> Build {
  Build(environment: environment(ebins), fingerprints: fingerprints(ebins))
}

/// Fingerprints every function compiled into the given ebin directories.
@external(erlang, "test_impact_fingerprint_ffi", "fingerprints")
pub fn fingerprints(ebins: List(String)) -> Dict(FunctionKey, String)

/// The OTP and ERTS releases, and the start configuration of each
/// application in the given ebin directories.
@external(erlang, "test_impact_fingerprint_ffi", "environment")
fn environment(ebins: List(String)) -> Environment
