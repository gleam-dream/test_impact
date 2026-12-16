import consts
import dep

pub fn cap(x: Int) -> Int {
  case x > consts.limit {
    True -> consts.limit
    False -> x
  }
}

pub fn with_base(x: Int) -> Int {
  x + dep.base()
}
