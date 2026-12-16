import hof

pub fn plus_two(x: Int) -> Int {
  hof.apply_twice(fn(y) { y + 1 }, x)
}
