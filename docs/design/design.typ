#import ".render/designlib.typ": *

#let title = [test_impact: run the tests a change can reach]
#let accent = "blue"
#let context_command = "nix run .#design-gate-context --"

#let body = [
  test_impact shortens the wait for test feedback while a Gleam change is
  being made. It runs only the tests that entered code the change touched, and
  leaves the full suite to run on merge, where it remains the gate.

  #section(title: "Foundation", lead: "An accelerator in front of a gate, never the gate itself.", body: [
    #goal(title: "Give fast feedback on every commit of a pull request")[
      A developer or a coding agent learns within seconds to minutes whether
      the tests near the change still pass, instead of waiting for the whole
      suite. Across the libraries it was tried on, a change ran a quarter to a
      third of the suite.
    ]
    #goal(title: "Install and run like gleeunit")[
      A project adds one dev dependency and runs one command, in the same shell
      and against the same services as `gleam test`. It needs no build plugin,
      no recompilation and no configuration to start.
    ]
    #no-goal(title: "Replace the full run on merge")[
      Selection can skip a test that a change breaks: one that depends on state
      another test left behind, on a file read at runtime, or on a program
      outside the BEAM. The full suite on merge catches those. #adr(1) records
      why the tool accepts these misses instead of tracking state.
    ]
    #no-goal(title: "Support the JavaScript target")[
      The selection needs the BEAM's JIT function counters. On the JavaScript
      target the tool runs every test.
    ]
    #invariant(title: "When the tool cannot select, it runs every test", enforcement: "mechanism")[
      A missing or unreadable map, a different OTP or ERTS release, changed
      application configuration, a VM without the JIT, and an unsupported test
      runner each lead to a full run. The tool never falls back to a weaker
      selection.
    ]
    #invariant(title: "Every selection explains itself", enforcement: "mechanism")[
      For each test that runs, the tool can name why: a changed function it
      entered, a new test, or a test that was not passing. For the rest it can
      say that they entered no changed function.
    ]
    #principle(title: "Prefer a simple rule a reader can predict")[
      One rule — a test runs when it entered a function whose compiled code
      changed — covers most changes and is easy to second-guess. Precision
      that needs tracing, state tracking or database knowledge is left out
      until misses at merge show it is worth its cost.
    ]
  ])

  #section(title: "System at a glance", lead: "One record of what each test entered, compared with what the build changed.", body: [
    #diagram(
      review-id: "selection-flow",
      altitude: "L2",
      viewpoint: "runtime",
      title: "A test run selects, runs and refreshes the map",
      flow: "left-to-right",
      accent: accent,
      nodes: (
        (id: "command", label: "Command", sub: "gleam run -m test_impact", kind: "component"),
        (id: "fingerprints", label: "Fingerprints", sub: "of the current build", kind: "component"),
        (id: "map", label: "Test map", sub: ".test_impact/", kind: "database"),
        (id: "selection", label: "Selection", kind: "component"),
        (id: "runner", label: "Runner", sub: "child VM with counters", kind: "component"),
        (id: "tests", label: "Project tests", sub: "gleeunit layout", kind: "external-system"),
      ),
      edges: (
        (from: "command", to: "fingerprints", relation: "call", label: "fingerprint the build"),
        (from: "command", to: "selection", relation: "call", label: "select"),
        (from: "selection", to: "map", relation: "dataflow", label: "reads entered functions"),
        (from: "fingerprints", to: "selection", relation: "dataflow", label: "changed functions"),
        (from: "command", to: "runner", relation: "call", label: "run the selection"),
        (from: "runner", to: "tests", relation: "call", label: "one EUnit run"),
        (from: "runner", to: "map", relation: "dataflow", label: "refresh what ran"),
      ),
      caption: [The map records, for each test, the functions it entered and
        the fingerprints they had. The next run compares those fingerprints
        with the current build. A test that did not run keeps its entry, which
        stays valid because it entered nothing that changed.],
    )
    #points(
      [A #term("term-fingerprint") is taken from the compiled code, after the
        compiler's inlining. An inlined helper or constant therefore changes
        the function it was folded into, and a path or Hex dependency, FFI
        code and the tests themselves are fingerprinted like the project.],
      [Gleam has no macros, no compile-time configuration and no dynamic
        dispatch outside FFI. A function a test did not enter cannot change
        what that test does, except through runtime state. That is what makes
        a function-level rule sound enough for an accelerator here.],
      [The map is not tied to a commit. Any older map can be compared with any
        build, so a pull request can use the newest map from main.],
    )
  ])

  #section(title: "End-to-end walkthrough", lead: "A pull request selects; a merge runs everything and rebuilds the map.", body: [
    *Pull request commit.* CI restores the newest map from main and runs
    `gleam run -m test_impact`. The command fingerprints the build,
    selects the tests that entered a changed function, adds new tests and tests
    that were failing, and runs them in one EUnit run in a child VM. It prints what
    it ran and why, and what it skipped. A test that fails is run once more on
    its own before it is reported.

    A project whose selection is too slow for one runner splits it across
    several: each runner computes the same selection and runs only its
    shard.

    *Agent at work.* A coding agent reads the output, sees that its change
    touched a database query or a shared table, and adds the tests it suspects
    by name. It knows the merge run catches what it misses.

    *Merge.* The merge queue, or the required check, runs `gleam test`, which
    stays the gate. On main, `gleam run -m test_impact -- --full` runs every
    test and writes a fresh map for the next pull requests. When that run is
    too slow for one runner, each runner runs its shard of every test and
    writes the map of its own tests, and a last step merges the parts into
    the map.
  ])

  #section(title: "Units", lead: "Five parts: the command, the runner, fingerprints, the map and selection.", body: [
    #unit(
      id: "command",
      title: "Command",
      overview: [The entry point a project runs with `gleam run -m
        test_impact`. It decides whether to select or run everything,
        composes the other units, and reports to the person or agent that ran
        it.],
      interface: (
        [Run the selected tests, refreshing the map for those that ran.],
        [Run every test and rebuild the map.],
        [Add tests by name to a selection.],
        [Run one shard of N: the same selection, or every test, of which
          this run takes its share.],
        [Explain why one test would run or be skipped.],
        [Merge the maps that the shards of one run of every test wrote.],
      ),
      invariants: (
        [Exits with failure when any test that ran failed, and only then.],
        [Ends every run with what it ran and why, and how many it skipped. The
          machine-readable report names every test that ran, with its reason
          and outcome, and every test it skipped. A full run lists only its
          failures as text.],
        [A shard of a selection writes no map. The map takes the build's
          fingerprints whole, which is sound only when every test that
          entered a changed function ran, and the other shards ran some of
          them. A shard of a run of every test writes the map of its own
          tests only, a part to merge; a test it leaves out counts as new.
          A shard's report names the tests it left to the other shards.],
      ),
      side-effects: (
        [Writes the map through the map unit, except in a shard of a
          selection. Nothing else outside the build directory.],
      ),
      verification: [`sh dev/test` runs the scenario suite against the
        command.],
      paths: ("src",),
    )

    #unit(
      id: "runner",
      title: "Runner",
      overview: [Finds the project's tests as gleeunit does and runs them in
        one EUnit run, in a VM started with the JIT function counters,
        recording each test's outcome and the functions it entered.],
      interface: (
        [Discover tests: exported functions ending in `_test`, and EUnit
          generators ending in `_test_`, in every module under `test/`.],
        [Run a list of tests and answer, for each, its outcome and the
          functions it entered.],
      ),
      invariants: (
        [Starts the project's OTP application before the tests, as `gleam
          test` does.],
        [The tests share one test process, as under `gleam test`: a process
          a test starts linked to itself outlives that test, and a later test
          can use it.],
        [A test's outcome matches what gleeunit reports for it in the same
          run, timeouts included. A timeout ends the shared test process; the
          tests after it run on in a new one, where gleeunit would cancel
          them.],
        [In a selection, a failing test is run once more in a fresh VM before
          it counts as failed, because a subset puts tests next to new
          neighbours. A full run reruns nothing.],
      ),
      side-effects: (
        [Whatever the tests themselves do. The runner adds no state of its
          own.],
      ),
      verification: [Scenario tests that compare its outcomes with gleeunit's
        on the same project.],
      paths: ("src/test_impact/internal/run",),
    )

    #unit(
      id: "fingerprints",
      title: "Fingerprints",
      overview: [Reads every compiled module of the build and gives each
        function a #term("term-fingerprint"): a hash of its code that changes
        exactly when its behaviour can.],
      interface: (
        [Fingerprint every function of the build, the project's dependencies
          and tests included.],
      ),
      invariants: (
        [Rebuilding unchanged source never changes a fingerprint.],
        [An edit elsewhere in a module never changes the fingerprint of a
          function whose own code did not change: source positions and
          module-wide numbering are left out.],
        [Any change to a function's compiled code, a literal included, changes
          its fingerprint.],
      ),
      side-effects: (),
      verification: [Scenario tests: an inlined helper, a constant, a path
        dependency, an FFI function and generated SQL text each change the
        right fingerprint; a comment and an unrelated lambda change none.],
      paths: ("src/test_impact/internal/build",),
    )

    #unit(
      id: "map",
      title: "Test map",
      overview: [The stored record of the last run of each test: the functions
        it entered with their fingerprints, and its outcome, together with the
        runtime environment it ran in.],
      interface: (
        [Read the map, or answer that there is none usable.],
        [Replace the entries of the tests that just ran, keeping the rest.],
        [Merge maps recorded from the same build, each holding other tests.],
      ),
      invariants: (
        [An entry is replaced only by a newer run of the same test.],
        [A map written by another OTP or ERTS release, or another format
          version, is treated as absent.],
        [Maps merge only when they share the environment and every
          fingerprint, and no test is in two of them; otherwise the merge is
          refused.],
      ),
      side-effects: (
        [Writes `.test_impact/` at the project root. A failed write leaves the
          previous map in place.],
      ),
      verification: [Round-trip, refresh and merge tests.],
      paths: ("src/test_impact/internal/map",),
    )

    #unit(
      id: "selection",
      title: "Selection",
      overview: [Decides which tests run, from the map and the current
        fingerprints, and why.],
      interface: (
        [Answer the tests to run, each with its reason, and the tests skipped.],
        [Split the tests to run into N shards.],
      ),
      invariants: (
        [A test runs when it is new, was not passing, or entered a function
          whose fingerprint changed or that no longer exists.],
        [Every test runs when the map is absent or the environment changed.],
        [The N shards of one list of tests together hold each test exactly
          once. A test module's tests stay together in one shard, in their
          order, because a test can rely on what an earlier one in its
          module left. The split depends only on the list, so every runner
          given the same map and build computes the same shards.],
      ),
      side-effects: (),
      verification: [`python3 dev/scenarios.py` applies one kind of change
        at a time to the project in `scenarios/` and checks the tests that
        run, and the misses the design accepts.],
      paths: ("src/test_impact/internal/select",),
    )
  ])

  #pending-ledger(
    pending-entry(title: "Whether data files under priv/ should select tests", kind: "ruling", since: "2026-12-16")[
      A change to a data file read at runtime selects nothing today. One
      dash-crm pull request changed recipe files that 175 tests read. Undecided:
      leave it to the merge run, run every test when `priv/` changes, or trace
      file reads.
    ],
  )
]
