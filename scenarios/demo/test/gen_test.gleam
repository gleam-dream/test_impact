import greet

pub type Atom

@external(erlang, "erlang", "binary_to_atom")
fn atom(name: String) -> Atom

pub fn slow_test_() {
  #(atom("timeout"), 10, fn() {
    assert greet.hello("b") == "Hello, b"
  })
}
