<!-- design-units:begin -->
<!-- Generated from the design layer by design-units. Do not edit between these markers: change the unit in its Typst source and regenerate. -->
<!-- prettier-ignore-start -->

## Design unit: Command

Overview: The entry point a project runs with `gleam run -m
test_impact`. It decides whether to select or run everything, composes the other units, and reports to the person or agent that ran it.

Interface:

- Run the selected tests, refreshing the map for those that ran.
- Run every test and rebuild the map.
- Add tests by name to a selection.
- Run one shard of N: the same selection, or every test, of which this run takes its share.
- Explain why one test would run or be skipped.
- Merge the maps that the shards of one run of every test wrote.

Invariants:

- Exits with failure when any test that ran failed, and only then.
- Ends every run with what it ran and why, and how many it skipped. The machine-readable report names every test that ran, with its reason and outcome, and every test it skipped. A full run lists only its failures as text.
- A shard of a selection writes no map. The map takes the build's fingerprints whole, which is sound only when every test that entered a changed function ran, and the other shards ran some of them. A shard of a run of every test writes the map of its own tests only, a part to merge; a test it leaves out counts as new. A shard's report names the tests it left to the other shards.

Side effects:

- Writes the map through the map unit, except in a shard of a selection. Nothing else outside the build directory.

Verification: `sh dev/test` runs the scenario suite against the command.

Source: [docs/design/design.typ#unit-command](../docs/design/design.typ#unit-command)

Full unit: `nix run .#design-gate-context -- docs/design --unit command`

<!-- prettier-ignore-end -->
<!-- design-units:end -->
