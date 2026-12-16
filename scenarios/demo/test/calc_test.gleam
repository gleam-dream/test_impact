import calc

pub fn double_test() {
  assert calc.double(2) == 4
}

pub fn bounded_test() {
  assert calc.bounded_double(80) == 100
}
