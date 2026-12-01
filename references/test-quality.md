# Test quality: assessing T1 to T8

Adapted from the Superpowers `writing-good-tests` reference (see `sources.md`). This file
explains how to judge the criteria in `SKILL.md` and adds no criteria.

## Two questions every test must answer

1. **Which production change would make this test fail, and is that change a bug or a
   decision?** A test earns its place by catching a wrong branch, a missing side effect, a
   wrong argument, a boundary case, or a broken contract. If only an intentional decision can
   fail it (an internal constant no requirement fixes, incidental wording, private
   structure), it is a change detector: it fires on redesign and sleeps through bugs (T7).
   A value the requirement or a public contract fixes (a size limit, an error code, a
   user-facing message) is not internal; pinning it as a literal is T2, below.
2. **Does it exercise the real thing?** Mocks replace slow or external operations. The
   behavior under test, and the side effects the test depends on, stay real (T6).

## Judging each criterion

**T1 Observable behavior.** The test calls the code the way its user does (public function,
HTTP route, CLI, UI) and checks the result that user would see. Asserting that a script or
config contains a line proves only that the source is the source: run it and assert outputs,
exit codes, or side effects. Framework mechanics (that a router calls a registered handler)
are the framework's tests, not yours; test your contract at the boundary (the route you
register, the query you emit, the payload you produce).

**T2 Independent expectations.** The expected value comes from somewhere the implementation
cannot influence: a literal, a hand-checked fixture, or a relation the requirement states
between input and output. Table-driven tests with literal `want` values are the preferred
shape.

```
// mirror assertion: both sides come from the same code; passes whatever it does
expected = buildQuery({tag: 'urgent'});   assert buildQuery({tag: 'urgent'}) == expected
// independent: derived by hand
assert buildQuery({tag: 'urgent'}) == 'tag:"urgent"'
// independent: the requirement says what goes in comes out unchanged
assert decode(encode(original)) == original     // compare the bytes, not their length
```

Expected values hidden behind loops, builders, or helpers that share logic with the
implementation are the same defect in disguise. A weaker property than the requirement
states (same length instead of same bytes, "some error" instead of this error) is not an
independent expectation either; it passes implementations the requirement rejects.

Restating a production constant in a test is not duplication (C3): if the upload limit is
5 MiB, the test says `5 * 1024 * 1024` bytes are accepted and one more byte is rejected, as
literals. Importing the limit from the production module and asserting against it would pass
whatever the limit became, which is exactly the regression the test exists to catch.

**T3 Case coverage.** For each PRD behavior list: the normal case; boundaries (zero, one,
max, empty, off-by-one, unicode, timezone); failure (invalid input, unauthorized, upstream
error, timeout); state transitions (from each valid state, the allowed and disallowed
moves). Missing cases are named in the report, not assumed.

**T4 Regressions.** A fixed defect gets a test that fails on the unfixed code. When
implementing, prove it: run the test red before the fix, green after. When reviewing, read
the test and ask whether the original symptom would have made it fail; do not demand
history.

**T5 Boundaries integrated.** API contracts, persistence queries, serialization formats,
and framework wiring deserve a test against the real boundary at the tier the repository
already uses (in-process server, test database, fixture files). Unit tests of a mocked
boundary do not count as coverage of the boundary.

**T6 Honest doubles.**
- The mock's existence earns no assertions. An assertion that a mock was present, that a
  `*-mock` element rendered, or that the mock returned the value you gave it passes when
  the mock exists and says nothing about the component. Assert the real component's
  behavior or remove the assertion. Asserting what the code sent to the double (recipient,
  arguments, count, order) is different: when that outbound interaction is the contract,
  it is the behavior, and the assertion stays.
- Mock at the right level: learn the real method's side effects first; mock the slow or
  external layer below them and keep what the test depends on real. A mock that swallows
  the write another step reads produces a green test and a broken integration.
- Make doubles specific: when arguments, counts, or order are part of the contract, assert
  them; a fake that accepts anything verifies nothing. Give each branch (success, error,
  malformed) its own fixture.
- Mirror real data completely: a partial mock passes while downstream code reads the field
  you left out.
- Production classes carry production methods only: cleanup only tests need lives in test
  utilities, not as a `destroy()` on the real class.
- When mock setup outgrows the test, or mocks drift from the real component, switch to an
  integration test with real components.

**T7 Refactor-tolerant.** Renaming a private helper, moving a function, or changing an
internal data structure must not break the test; changing the observable result must.

**T8 Repeatable and diagnostic.** No dependence on wall clock, test order, shared mutable
state, network, or leftovers from a previous run; inject time and randomness. A failure
message names the behavior and the actual versus expected values, so the reader does not
need to rerun under a debugger to know what broke.

## Tests to reject

- No assertion, or asserts only that no exception was thrown.
- Rejection tests that accept any failure: a bare `status >= 400`, `ok === false`, or an
  unconditional `toThrow()` / `assert.rejects()` with no matcher. A stale fixture or an
  earlier guard produces a different rejection and the test stays green after the branch
  under test is deleted. Assert the specific reason, code, or message.
- Mirror assertions (T2) and expectations computed by the code under test.
- Assertions that a mock exists or returned its canned value, on test IDs of mocks, or on
  source text (T1, T6).
- Tests added to raise a coverage number that check no outcome or side effect.
- Tests that depend on the framework still working but not on the code under test.
- Snapshot or golden tests with no reviewed, meaningful baseline.
- Tests that pass only in a fixed order or only on the author's machine.

## The mutation check

Before finishing (implementing) or signing off (reviewing), mentally mutate the production
code and ask which test fails. For each realistic mutation at least one should:

- wrong constant or argument; wrong branch taken; missing state change or side effect;
  empty or default return; missing validation for zero, empty, null, unauthorized, or
  malformed input; a rejection branch deleted (does a test fail, or does a different
  rejection satisfy it?).

A mutation nothing catches marks a behavior as unprotected, or a test as tautological. Where
the repository has a mutation tool (`checks.sh list` reports it), run it on the business
logic the change touches and report survivors; where it has none, report the manual check.
List the missing tool as UNAVAILABLE only when its absence changes the conclusion (for
example, business logic the manual check cannot cover with confidence); a change that
touches no business logic does not get a mutation gap in its report.

## Implementing versus reviewing

- Implementing: failing test first where practical; see it fail for the expected reason;
  smallest change to pass; refactor green. Ship the tests the behavior needs and only
  those; trivial code and prose earn none.
- Reviewing: judge the tests that exist and the evidence provided. The author's commit
  order is not evidence either way. "Would this suite catch the realistic breaks of this
  change?" is the question.
