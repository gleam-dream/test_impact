/// Asks the server the tests share, starting it on the first call.
@external(erlang, "shared_server", "ping")
pub fn ping() -> String
