# Select by entered functions and leave the gate to merge

<a id="adr-0001"></a>

- Decided 2026-12-15. test_impact selects a test when it entered a function whose compiled code changed, plus new and failing tests, and nothing else. The full suite on merge stays the gate.
- The evaluation also built a tracker that followed shared state between tests: ETS tables, `persistent_term` keys, application environment, registered processes and one channel per database, plus file and environment-variable reads. With it, no breaking change in three libraries skipped a broken test. Without it, sinal skipped broken tests in 11 of 35 breaking changes and grind in 2 of 10.
- The tracker cost precision and code. sinal ran 51% of its suite per change instead of 28%, grind 78% instead of 31%, and building the map rose from about one suite run to 1.6 times one. Tests that trace their own processes failed under it. On dash-crm, file tracking selected hundreds of tests because a temporary path changes between shells.
- A missed test costs a late failure at merge, never a broken main. For an accelerator that trade favours the simple rule. State tracking can return as an opt-in where misses at merge prove costly.
