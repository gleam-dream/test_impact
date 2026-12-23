"""Checks what test_impact selects for each kind of change.

Copies scenarios/ to a scratch directory, records a map with a full run, then
for each scenario applies one edit, runs the selection and compares the tests
that ran with the expected set. Every scenario starts from the same map.

Run from the repository root: python3 dev/scenarios.py
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# (name, file, old, new, tests that must run, tests it breaks that may be skipped)
# A skipped broken test is a miss the design accepts: the full run on merge
# catches it. See docs/adr/0001.
SCENARIOS = [
    (
        "guard in a clause the test never took",
        "src/calc/util.gleam",
        "_ if x < lo -> lo",
        "_ if x > 50 -> lo",
        {"calc_test:bounded_test"},
        set(),
    ),
    (
        "private helper the compiler inlined",
        "src/inl.gleam",
        "x * 3",
        "x * 4",
        {"scenario_test:inlined_helper_test"},
        set(),
    ),
    (
        "pub const used by another module",
        "src/consts.gleam",
        "limit = 10",
        "limit = 5",
        {"scenario_test:const_test"},
        set(),
    ),
    (
        "path dependency",
        "../dep/src/dep.gleam",
        "  5",
        "  6",
        {"scenario_test:path_dep_test"},
        set(),
    ),
    (
        "Erlang FFI function",
        "src/demo_ffi.erl",
        "triple(X) -> X * 3.",
        "triple(X) -> X * 4.",
        {"scenario_test:ffi_test"},
        set(),
    ),
    (
        "test helper module",
        "test/support/fixtures.gleam",
        "21",
        "22",
        {"helper_test:fixture_test"},
        set(),
    ),
    (
        "closure passed to another module",
        "src/uses.gleam",
        "y + 1",
        "y + 2",
        {"scenario_test:closure_test"},
        set(),
    ),
    (
        "code run by a spawned process",
        "src/worker.gleam",
        "x * 10",
        "x * 11",
        {"scenario_test:process_test"},
        set(),
    ),
    (
        "test outside a *_test module",
        "src/shape.gleam",
        "w * h",
        "w + h",
        {"shape_test:area_test", "extra_checks:extra_test"},
        set(),
    ),
    (
        "EUnit generator test",
        "src/greet.gleam",
        '"Hello, "',
        '"Hi, "',
        {"greet_test:hello_test", "gen_test:slow_test_"},
        set(),
    ),
    (
        "generated SQL query text",
        "src/sql.gleam",
        "select count(*)::int",
        "select (count(*) - count(*))::int",
        {"sql_test:count_kind_test"},
        set(),
    ),
    (
        "comment only",
        "src/calc.gleam",
        "import calc/util",
        "import calc/util\n\n// a note",
        set(),
        set(),
    ),
    (
        "new failing test",
        "test/brand_new_test.gleam",
        None,
        'pub fn brand_new_test() {\n  assert ellipsis() == "..."\n}\n\nfn ellipsis() {\n  "…"\n}\n',
        {"brand_new_test:brand_new_test"},
        set(),
    ),
    # The first test starts a server linked to its own process and the second
    # uses it. The baseline full run, which retries nothing, fails unless the
    # server outlives the first test, as under `gleam test`.
    (
        "server a test starts and a later test uses",
        "src/shared_server.erl",
        "N + 1}",
        "N + 2}",
        {"shared_test:first_starts_it_test", "shared_test:second_finds_it_test"},
        set(),
    ),
    # Accepted misses.
    (
        "data file read at runtime",
        "priv/data.txt",
        "c\n",
        "c\nd\n",
        set(),
        {"scenario_test:file_read_test"},
    ),
    (
        "state written by an earlier test",
        "test/state_test.gleam",
        'put("x")',
        'put("y")',
        {"state_test:a_writes_test"},
        {"state_test:b_reads_test"},
    ),
]

# Changing an environment variable changes no code; the test that reads it
# is an accepted miss.
ENV_SCENARIO = (
    "environment variable",
    {"DEMO_MODE": "off"},
    set(),
    {"scenario_test:env_test"},
)

BASE_ENV = {"DEMO_MODE": "on"}


def gleam_run(project, args, env_overrides):
    env = {**os.environ, **BASE_ENV, **env_overrides}
    return subprocess.run(
        ["gleam", "run", "-m", "test_impact", "--", *args],
        cwd=project,
        env=env,
        capture_output=True,
        text=True,
    )


def report(project):
    with open(os.path.join(project, ".test_impact", "report.json")) as f:
        return json.load(f)


def check(name, project, map_copy, env, expected, misses):
    shutil.copy(map_copy, os.path.join(project, ".test_impact", "map"))
    result = gleam_run(project, [], env)
    doc = report(project)
    ran = {r["test"] for r in doc["ran"]}
    failed = {r["test"] for r in doc["ran"] if r["outcome"] == "failed"}
    problems = []
    if ran != expected:
        problems.append(f"ran {sorted(ran)}, expected {sorted(expected)}")
    caught_misses = misses & ran
    if caught_misses:
        problems.append(
            f"now runs accepted misses {sorted(caught_misses)}: update the scenario"
        )
    # Every failure is printed with its reason; a test the listener never
    # answered for means the listener crashed and the reason was lost.
    unprinted = {t for t in failed if f"FAIL {t}" not in result.stdout}
    if unprinted:
        problems.append(f"failed tests with no FAIL line {sorted(unprinted)}")
    if "EUnit reported no outcome" in result.stdout:
        problems.append("a test got no outcome from EUnit")
    status = "ok  " if not problems else "FAIL"
    print(
        f"{status} {name}: ran {len(ran)}"
        + (f", accepted misses {sorted(misses)}" if misses else "")
    )
    for p in problems:
        print(f"       {p}")
    if problems:
        print(result.stdout[-2000:], result.stderr[-2000:])
    return not problems


def check_all(project, map_copy, suffix=""):
    ok = True
    for name, path, old, new, expected, misses in SCENARIOS:
        revert = edit(project, path, old, new)
        try:
            ok &= check(name + suffix, project, map_copy, {}, expected, misses)
        finally:
            revert()
    return ok


# Fails the first time it runs and passes in any later VM.
RETRIED_TEST = """-module(retried_test).
-export([second_time_test/0]).
second_time_test() ->
    Marker = "build/retried",
    Seen = filelib:is_file(Marker),
    ok = file:write_file(Marker, <<>>),
    true = Seen.
"""


def check_commands(project, map_copy):
    """What the command answers beyond which tests a change selects."""
    problems = []

    def expect(name, args, code, *texts):
        result = gleam_run(project, args, {})
        output = result.stdout + result.stderr
        if result.returncode != code:
            problems.append(f"{name}: exited {result.returncode}, expected {code}")
        problems.extend(
            f"{name}: did not print {text!r}" for text in texts if text not in output
        )
        return output

    map_path = os.path.join(project, ".test_impact", "map")
    shutil.copy(map_copy, map_path)
    expect(
        "why, unchanged",
        ["why", "calc_test:bounded_test"],
        0,
        "calc_test:bounded_test is skipped: it entered no changed function",
    )
    expect("why, unknown", ["why", "no:such_test"], 2, "no test named no:such_test")
    expect("merge, no parts", ["merge"], 2, "merge takes the maps to combine")

    _, path, old, new, _, _ = SCENARIOS[0]
    revert = edit(project, path, old, new)
    try:
        reason = "entered changed calc@util:clamp/3"
        expect(
            "why, changed",
            ["why", "calc_test:bounded_test"],
            0,
            "calc_test:bounded_test runs: " + reason,
        )
        expect(
            "reasons",
            ["--include", "scenario_test:ffi_test"],
            1,
            f"failed  calc_test:bounded_test  ({reason})",
            "passed  scenario_test:ffi_test  (included by name)",
        )
    finally:
        revert()

    # A selected test that fails runs again, and the second result stands, in
    # the report and in the map.
    shutil.copy(map_copy, map_path)
    revert = edit(project, "test/retried_test.erl", None, RETRIED_TEST)
    try:
        expect(
            "retry",
            [],
            0,
            "running 1 failed test(s) again",
            "passed  retried_test:second_time_test  (new test)",
        )
        expect("after the retry", [], 0, "running 0 of ")
    finally:
        revert()

    os.remove(map_path)
    expect(
        "why, no map",
        ["why", "calc_test:bounded_test"],
        0,
        "calc_test:bounded_test runs: no map yet",
    )
    print(f"{'ok  ' if not problems else 'FAIL'} commands and reasons")
    for p in problems:
        print(f"       {p}")
    return not problems


def check_shards(project, map_copy, merged):
    """Two shards of a full run and of a selection: together they run each
    test once, each module in one shard. A selection's shards write no map; a
    full run's shards each write a part, merged into `merged`."""
    problems = []
    parts = []
    map_path = os.path.join(project, ".test_impact", "map")
    for name, args in [
        ("full run", ["--full"]),
        ("selection", ["--include", "calc_test", "--include", "scenario_test"]),
    ]:
        shutil.copy(map_copy, map_path)
        with open(map_path, "rb") as f:
            before = f.read()
        runs = []
        for k in (1, 2):
            result = gleam_run(project, [*args, "--shard", f"{k}/2"], {})
            doc = report(project)
            ran = [r["test"] for r in doc["ran"]]
            runs.append((set(ran), set(doc["other_shards"])))
            if result.returncode != 0:
                problems.append(f"{name} shard {k}/2 exited {result.returncode}")
            with open(map_path, "rb") as f:
                wrote = f.read() != before
            if name == "selection" and wrote:
                problems.append(f"{name} shard {k}/2 wrote the map")
            if name == "full run":
                if not wrote:
                    problems.append(f"{name} shard {k}/2 wrote no part")
                part = os.path.join(os.path.dirname(map_copy), f"part-{k}")
                shutil.copy(map_path, part)
                parts.append(part)
        (one, one_else), (two, two_else) = runs
        if one & two:
            problems.append(f"{name}: both shards ran {sorted(one & two)}")
        if one_else != two or two_else != one:
            problems.append(f"{name}: other_shards does not name the other shard")
        if not one or not two:
            problems.append(f"{name}: a shard ran nothing")
        modules_one = {t.split(":")[0] for t in one}
        modules_two = {t.split(":")[0] for t in two}
        if modules_one & modules_two:
            problems.append(
                f"{name}: modules split {sorted(modules_one & modules_two)}"
            )
    result = gleam_run(project, ["merge", *parts], {})
    if result.returncode != 0:
        problems.append(f"merge exited {result.returncode}: {result.stderr}")
    else:
        shutil.copy(map_path, merged)
    # A part recorded from another build does not merge.
    _, path, old, new, _, _ = SCENARIOS[0]
    revert = edit(project, path, old, new)
    try:
        gleam_run(project, ["--full", "--shard", "2/2"], {})
        other = os.path.join(os.path.dirname(map_copy), "part-other")
        shutil.copy(map_path, other)
    finally:
        revert()
    refused = gleam_run(project, ["merge", parts[0], other], {})
    if refused.returncode != 2 or "different builds" not in refused.stderr:
        problems.append(
            f"merging parts of two builds exited {refused.returncode}: "
            + refused.stderr
        )
    print(f"{'ok  ' if not problems else 'FAIL'} two shards: each test once")
    for p in problems:
        print(f"       {p}")
    return not problems


def edit(project, path, old, new):
    full = os.path.normpath(os.path.join(project, path))
    if old is None:
        with open(full, "w") as f:
            f.write(new)
        return lambda: os.remove(full)
    with open(full) as f:
        before = f.read()
    if before.count(old) != 1:
        raise SystemExit(f"{path}: expected exactly one {old!r}")
    with open(full, "w") as f:
        f.write(before.replace(old, new))

    def revert():
        with open(full, "w") as f:
            f.write(before)

    return revert


def main():
    scratch = tempfile.mkdtemp(prefix="test_impact_scenarios_")
    try:
        shutil.copytree(
            os.path.join(ROOT, "scenarios"),
            os.path.join(scratch, "scenarios"),
            ignore=shutil.ignore_patterns("build", ".test_impact"),
        )
        project = os.path.join(scratch, "scenarios", "demo")
        toml = os.path.join(project, "gleam.toml")
        with open(toml) as f:
            text = f.read()
        with open(toml, "w") as f:
            f.write(text.replace('path = "../.."', f'path = "{ROOT}"'))

        baseline = gleam_run(project, ["--full"], {})
        if baseline.returncode != 0:
            print(baseline.stdout, baseline.stderr)
            raise SystemExit("the baseline full run failed")
        map_copy = os.path.join(scratch, "baseline-map")
        shutil.copy(os.path.join(project, ".test_impact", "map"), map_copy)

        ok = check_all(project, map_copy)
        name, env, expected, misses = ENV_SCENARIO
        ok &= check(name, project, map_copy, env, expected, misses)
        merged = os.path.join(scratch, "merged-map")
        ok &= check_shards(project, map_copy, merged)
        # The merged map selects as the map of one unsharded full run does.
        ok &= check_all(project, merged, " (merged map)")
        ok &= check_commands(project, map_copy)
        sys.exit(0 if ok else 1)
    finally:
        shutil.rmtree(scratch, ignore_errors=True)


if __name__ == "__main__":
    main()
