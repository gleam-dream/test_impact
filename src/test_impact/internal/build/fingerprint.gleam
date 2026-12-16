//// Fingerprints of the compiled code in the build, and the runtime it runs
//// in.

import gleam/dict.{type Dict}
import test_impact/internal/map/test_map.{type Environment, type FunctionKey}

/// Fingerprints every function compiled into the given ebin directories.
@external(erlang, "test_impact_fingerprint_ffi", "fingerprints")
pub fn fingerprints(ebins: List(String)) -> Dict(FunctionKey, String)

/// The OTP and ERTS releases, and the start configuration of each
/// application in the given ebin directories.
@external(erlang, "test_impact_fingerprint_ffi", "environment")
pub fn environment(ebins: List(String)) -> Environment
