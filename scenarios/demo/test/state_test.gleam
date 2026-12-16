import effects

pub fn a_writes_test() {
  effects.put("x")
}

pub fn b_reads_test() {
  assert effects.get() == "x"
}
