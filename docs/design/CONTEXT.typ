#let terms = (
  (slug: "term-fingerprint", title: [Fingerprint], body: [A hash of one function's compiled code, with source positions and module-wide numbering left out, so it changes exactly when what the function does can change.]),
  (slug: "term-entered-function", title: [Entered function], body: [A function the JIT counters saw called at least once while one test ran, in any process.]),
  (slug: "term-test-map", title: [Test map], body: [The stored record, per test, of its entered functions with their fingerprints and its last outcome.]),
  (slug: "term-selection", title: [Selection], body: [The tests one run executes, each with the reason it runs.]),
  (slug: "term-full-run", title: [Full run], body: [A run of every test, which also rebuilds the test map. The gate on merge.]),
)
