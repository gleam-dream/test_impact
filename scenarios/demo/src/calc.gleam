import calc/util

pub fn double(x: Int) -> Int {
  x * 2
}

pub fn bounded_double(x: Int) -> Int {
  util.clamp(double(x), 0, 100)
}
