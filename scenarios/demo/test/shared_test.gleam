//// Two tests that share a server the first one starts: under `gleam test`
//// it lives for the whole run, so the second test finds it.

import shared

pub fn first_starts_it_test() {
  assert shared.ping() == "pong"
}

pub fn second_finds_it_test() {
  assert shared.ping() == "pong"
}
