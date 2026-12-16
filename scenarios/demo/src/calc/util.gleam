pub fn clamp(x: Int, lo: Int, hi: Int) -> Int {
  case x {
    _ if x < lo -> lo
    _ if x > hi -> hi
    _ -> x
  }
}
