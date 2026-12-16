import calc
import support/fixtures

pub fn fixture_test() {
  assert calc.double(fixtures.sample()) == 42
}
