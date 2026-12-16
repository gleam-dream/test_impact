@external(erlang, "demo_ffi", "triple")
pub fn triple(x: Int) -> Int

@external(erlang, "demo_ffi", "read_count")
pub fn read_count() -> Int

@external(erlang, "demo_ffi", "mode")
pub fn mode() -> String

@external(erlang, "demo_ffi", "put")
pub fn put(v: String) -> Nil

@external(erlang, "demo_ffi", "get")
pub fn get() -> String

@external(erlang, "demo_ffi", "spawn_work")
pub fn spawn_work(x: Int) -> Int
