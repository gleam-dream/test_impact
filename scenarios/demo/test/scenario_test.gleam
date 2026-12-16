import effects
import inl
import user
import uses

pub fn inlined_helper_test() {
  assert inl.f(2) == 7
}

pub fn const_test() {
  assert user.cap(50) == 10
}

pub fn path_dep_test() {
  assert user.with_base(1) == 6
}

pub fn ffi_test() {
  assert effects.triple(2) == 6
}

pub fn file_read_test() {
  assert effects.read_count() == 3
}

pub fn env_test() {
  assert effects.mode() == "on"
}

pub fn closure_test() {
  assert uses.plus_two(0) == 2
}

pub fn process_test() {
  assert effects.spawn_work(2) == 20
}
