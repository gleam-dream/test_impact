# test_impact

Test impact analysis (TIA) for Gleam on the BEAM: run only the tests your
change can reach. It works on the Erlang target only; the JavaScript target
is not supported.

```console
$ gleam run -m test_impact
test_impact: running 3 of 18 tests
  passed  calc_test:double_test  (entered changed calc:double/1)
  passed  calc_test:bounded_test  (entered changed calc:bounded_double/1)
  passed  helper_test:fixture_test  (entered changed calc:double/1)
test_impact: 3 passed, 0 failed, 15 skipped (they entered no changed function); report in .test_impact/report.json
```

It's an accelerator: fast feedback while you work and on pull requests. It
doesn't replace `gleam test`, which still runs the whole suite before a merge.

## How it works

1. **Record.** test_impact runs each test with the BEAM's JIT function counters
   switched on, and saves which functions the test entered. This is the
   _map_, in `.test_impact/map`.
2. **Fingerprint.** It hashes the compiled code of every function in the
   build, dependencies included. Line numbers and compiler-generated names are
   left out, so moving code or editing a comment changes nothing.
3. **Select.** On the next run it compares the fingerprints with the ones in
   the map. A test runs when it:
   - entered a function whose code changed or that no longer exists,
   - is new, or
   - didn't pass last time.

   Every other test is skipped.

4. **Refresh.** After the run, the map holds the new fingerprints and the
   functions each test that ran entered.

It runs every test instead of selecting when:

- there's no map yet,
- the OTP or ERTS version, or an application's start configuration, changed,
- the VM has no function counters (OTP before 27, or no JIT), or
- you pass `--full`.

### What it can miss

Selection only sees code a test entered. It can skip a test that depends on
something other than code:

- a file read at runtime, such as a fixture under `priv/`;
- an environment variable;
- state another test left behind, such as rows in a database;
- a program outside the BEAM.

That's the price of speed, and the full `gleam test` before merge catches it.
When you know a test depends on one of these, name it with `--include`.

## Requirements

- The Erlang target. test_impact runs on the BEAM and cannot select tests
  for the JavaScript target.
- OTP 27 or later with the JIT. On an older OTP, or without the JIT, every
  test runs and no map is recorded.
- Tests laid out for gleeunit: modules under `test/`, test functions ending in
  `_test`, EUnit generators ending in `_test_`.

## Install

Add it as a dev dependency, and keep its data out of Git:

```sh
gleam add --dev test_impact
echo .test_impact/ >> .gitignore
```

## Local development

Run it wherever you run `gleam test`: the same shell, environment variables
and services, such as a database.

```sh
gleam run -m test_impact                          # the tests your change can reach
gleam run -m test_impact -- --full                # every test; rebuilds the map
gleam run -m test_impact -- --include user_test   # also run a whole module
gleam run -m test_impact -- --include user_test:create_test   # or one test
gleam run -m test_impact -- why user_test:create_test         # would it run, and why?
```

A typical loop:

1. The first run has no map, so it runs everything and records one.
2. Edit code, then run `gleam run -m test_impact`. Only the tests that reach
   your edit run.
3. A failing test keeps running on every pass until it passes, even if you
   don't touch its code again.

Each run compares against the map from the **previous run**, not against
`main`. Once a selection has run your edit, it counts as seen, and the next run
skips those tests unless you edit again. To check everything before you push,
run `--full`, or plain `gleam test`.

If the map ever seems wrong, delete `.test_impact/` and the next run starts
from scratch.

Every run also writes `.test_impact/report.json`: each test that ran with its
reason and outcome, every test it skipped, and, in a shard, the tests left to
the other shards. A coding agent can read it and
add with `--include` any test it suspects selection can't see.

Exit codes: `0` when every test that ran passed, `1` when one failed, `2` when
test_impact itself couldn't run, such as a bad argument or a build error.

## CI

The pattern is: select on pull requests, gate merges on the full suite.

| When           | Run                                  | Why                                        |
| -------------- | ------------------------------------ | ------------------------------------------ |
| Pull request   | `gleam run -m test_impact`           | Fast feedback from the newest `main` map   |
| Before merge   | `gleam test`                         | The gate: the whole suite, as usual        |
| Push to `main` | `gleam run -m test_impact -- --full` | Records the map the next pull requests use |

With GitHub Actions, after your usual checkout and Gleam setup steps:

```yaml
# Job on push to main: record the map and cache it.
- run: gleam run -m test_impact -- --full
- uses: actions/cache/save@v4
  with:
    path: .test_impact/map
    key: test-impact-${{ github.sha }}

# Job on pull requests: restore the newest map from main, then select.
- uses: actions/cache/restore@v4
  with:
    path: .test_impact/map
    key: test-impact-${{ github.sha }}
    restore-keys: test-impact-
- run: gleam run -m test_impact
```

Keep the `gleam test` job as the required check, or run it in the merge queue.

Notes:

- A pull request can read caches saved on the default branch, and the
  `test-impact-` prefix restores the newest one.
- An older map is safe: everything that changed since it was recorded counts
  as changed, so it only selects more tests.
- No map, such as on a new repository or after the cache expired, means every
  test runs. That's slower, but still correct.
- The `--full` job on `main` doesn't gate anything, so it can run alongside
  your other jobs.

### Splitting a selection across runners

When the selection is too slow for one runner, run it as a matrix with
`--shard K/N`. Every runner must restore the same map: then each computes the
same selection and runs only its share, so together they run each selected
test once. A prefix restore takes the newest map, which can change between
runners if `main` saves one meanwhile, so pick the key once and restore that
exact key on every runner:

```yaml
jobs:
  map-key:
    runs-on: ubuntu-latest
    permissions:
      actions: read
    outputs:
      key: ${{ steps.newest.outputs.key }}
    steps:
      - id: newest
        env:
          GH_TOKEN: ${{ github.token }}
          DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}
        run: |
          key=$(gh api "repos/$GITHUB_REPOSITORY/actions/caches?key=test-impact-&ref=refs/heads/$DEFAULT_BRANCH&sort=created_at&direction=desc" \
            --jq '.actions_caches[0].key // "none"')
          echo "key=$key" >> "$GITHUB_OUTPUT"

  impact:
    needs: map-key
    runs-on: ubuntu-latest
    strategy:
      matrix:
        shard: [1, 2, 3, 4]
    steps:
      # ... your usual checkout and Gleam setup steps, then:
      - uses: actions/cache/restore@v4
        with:
          path: .test_impact/map
          key: ${{ needs.map-key.outputs.key }}
      - run: gleam run -m test_impact -- --shard ${{ matrix.shard }}/4
```

With no map saved, the key is `none`, nothing is restored, and every shard
splits the whole suite the same way.

A test module's tests stay together on one runner, in their order. The split
balances the number of tests, not their run time. A shard of a selection
writes no map, because the other shards ran part of the selection.

### Recording the map across runners

When the `--full` run on `main` is too slow for one runner, split it the same
way. Each shard of `--full` writes the map of its own tests, and a last job
merges the parts:

```yaml
jobs:
  map-part:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        shard: [1, 2, 3, 4]
    steps:
      # ... your usual checkout and Gleam setup steps, then:
      - run: gleam run -m test_impact -- --full --shard ${{ matrix.shard }}/4
      - uses: actions/upload-artifact@v4
        if: ${{ !cancelled() && hashFiles('.test_impact/map') != '' }}
        with:
          name: test-impact-map-${{ matrix.shard }}
          path: .test_impact/map
          include-hidden-files: true

  map:
    needs: map-part
    if: ${{ !cancelled() }}
    runs-on: ubuntu-latest
    steps:
      # ... your usual checkout and Gleam setup steps, then:
      - uses: actions/download-artifact@v4
        with:
          pattern: test-impact-map-*
          path: parts
      - run: gleam run -m test_impact -- merge parts/*/map
      - uses: actions/cache/save@v4
        with:
          path: .test_impact/map
          key: test-impact-${{ github.sha }}
```

`merge` refuses parts recorded from different builds. A part that is missing,
because its runner failed, leaves its tests out of the map; the next pull
requests count them as new and run them.

### Why `gleam test` stays the gate

test_impact runs only the tests a change can reach, in one EUnit run as
`gleam test` does, but without the tests it skipped. A test that only passes
after another one, or only fails when run with others, can behave differently
under `gleam test`. Keeping `gleam test` as the gate also covers
everything in [What it can miss](#what-it-can-miss).

## Design

The design, with its rules and the misses it accepts, is in
[`docs/design/`](docs/design/design.typ).

## Thanks

test_impact is inspired by
[laser_beam_tia](https://github.com/Trellys-LLC/laser_beam_tia), test impact
analysis for Elixir's ExUnit by Trellys. Its use of the OTP 27 JIT function
counters to record what each test enters is the core this package builds on.
Gleam needs less of the rest, since it has no macros and no compile-time
configuration for a change to hide in.
