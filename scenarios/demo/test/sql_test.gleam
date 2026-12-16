import gleam/string
import sql

pub fn count_kind_test() {
  assert string.starts_with(sql.count_kind(), "select")
}
