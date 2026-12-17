// Splitting the tests to run across N runners.

import gleam/list
import gleam/string
import gleeunit/should
import test_impact/internal/select/selection

const tests = [
  "a:one_test", "a:two_test", "a:three_test", "b:one_test", "c:one_test",
  "c:two_test", "d:one_test",
]

fn shards(count: Int) -> List(List(String)) {
  numbers(1, count)
  |> list.map(fn(index) { selection.shard(tests, index, count) })
}

fn numbers(from: Int, to: Int) -> List(Int) {
  case from > to {
    True -> []
    False -> [from, ..numbers(from + 1, to)]
  }
}

fn module(id: String) -> String {
  case string.split_once(id, ":") {
    Ok(#(module, _)) -> module
    Error(Nil) -> id
  }
}

pub fn the_shards_hold_each_test_once_test() {
  list.each([1, 2, 3, 4, 9], fn(count) {
    let all = list.flatten(shards(count))
    list.length(all) |> should.equal(list.length(tests))
    list.sort(all, string.compare)
    |> should.equal(list.sort(tests, string.compare))
  })
}

pub fn a_module_stays_whole_and_in_order_test() {
  list.each(shards(3), fn(shard) {
    list.each(list.unique(list.map(shard, module)), fn(m) {
      list.filter(shard, fn(id) { module(id) == m })
      |> should.equal(list.filter(tests, fn(id) { module(id) == m }))
    })
  })
}

pub fn the_shards_are_balanced_by_test_count_test() {
  shards(2)
  |> list.map(list.length)
  |> should.equal([4, 3])
}

pub fn one_shard_is_every_test_test() {
  selection.shard(tests, 1, 1) |> should.equal(tests)
}

pub fn more_shards_than_modules_leaves_some_empty_test() {
  shards(6)
  |> list.filter(list.is_empty)
  |> list.length
  |> should.equal(2)
}
