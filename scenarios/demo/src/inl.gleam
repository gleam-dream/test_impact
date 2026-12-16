pub fn f(x: Int) -> Int {
  g(x) + 1
}

fn g(x: Int) -> Int {
  x * 3
}

pub fn h(x: Int) -> Int {
  let add = fn(y) { y + x }
  add(1)
}
