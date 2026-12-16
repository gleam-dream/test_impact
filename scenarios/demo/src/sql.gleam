//// Shaped like generated query code: one function per query, the SQL text
//// inline.

pub fn count_kind() -> String {
  "select count(*)::int from items where kind = $1"
}
