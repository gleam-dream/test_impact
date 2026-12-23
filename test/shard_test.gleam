// Splitting the tests to run across N runners.

import gleam/list
import test_impact/internal/select/selection.{Shard}

const a = ["a:one_test", "a:two_test", "a:three_test"]

const b = ["b:one_test"]

const c = ["c:one_test", "c:two_test"]

const d = ["d:one_test"]

fn shards(count: Int, indexes: List(Int)) -> List(List(String)) {
  let tests = list.map(list.flatten([a, b, c, d]), fn(id) { #(id, Nil) })
  list.map(indexes, fn(index) {
    let #(mine, others) = selection.shard(tests, Shard(index:, count:))
    assert others == list.filter(tests, fn(t) { !list.contains(mine, t) })
    list.map(mine, fn(pair) { pair.0 })
  })
}

// Each test is in one shard, a module's tests stay together and in order, and
// the largest module goes first, to the lightest shard.
pub fn whole_modules_are_spread_over_the_lightest_shards_test() {
  assert shards(1, [1]) == [list.flatten([a, b, c, d])]
  assert shards(2, [1, 2]) == [list.append(a, d), list.append(b, c)]
  assert shards(3, [1, 2, 3]) == [a, c, list.append(b, d)]
}

pub fn more_shards_than_modules_leaves_some_empty_test() {
  assert shards(6, [1, 2, 3, 4, 5, 6]) == [a, c, b, d, [], []]
}
