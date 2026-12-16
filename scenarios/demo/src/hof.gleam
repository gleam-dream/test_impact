pub fn apply_twice(f: fn(Int) -> Int, x: Int) -> Int {
  f(f(x))
}
