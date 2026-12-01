# Code cleanliness: assessing C1 to C6

Adapted from Robert C. Martin's `ub-mode` principles (see `sources.md`). This file explains how
to judge each criterion in `SKILL.md` and how to write a finding. It adds no criteria.

## How to judge

Ask, for the change in front of you, "what will the next person who changes this have to
know, find, or repeat?" A cleanliness finding is valid only when you can answer that with a
concrete maintenance problem. "I would have written it differently" is not one.

| Criterion | Ask | Signals of a problem | Not a problem |
| --- | --- | --- | --- |
| C1 Responsibilities | Can I state what this unit is for in one sentence without "and"? | A function parses input, applies a rule, and writes the response; a module changed for unrelated reasons in the same diff | A long but linear function that does one thing in the repo's usual style |
| C2 Control flow | Can I trace the path for the PRD's cases without a notebook? | Boolean flags steering later branches; deep nesting for the normal case; early returns mixed with cleanup that must run; special cases that duplicate the general path | A `switch` or dispatch table over a closed set; framework-imposed shapes |
| C3 One owner per rule | If this rule changes, how many production places must change? | The same threshold, format, or validation written twice in production code; a rule in code and again in configuration or data that production code reads; copy-pasted branches differing by a constant | Similar-looking code that encodes different decisions and would change independently; a test that states the rule's value as a literal (that is T2's independent expectation, and it is what catches the constant being changed by mistake); descriptive documentation of the behavior (keeping it current is a documentation task, not a C3 copy) |
| C4 Boundaries | Can the business rule be tested without I/O? Is input checked once where it enters? Does a failed outbound call surface as a failure? | Validation scattered through inner functions; rules that read the clock, env, or network inline; raw request objects passed deep into logic; a `catch` that returns a default or success after an external call failed; a missing timeout on a network call; stack traces, request bodies, or secrets written to logs or error responses | The repo's established seam (handler + pure helper, service layer, etc.), whatever it is named; an explicit, documented fallback the requirement asks for |
| C5 Abstractions | Which PRD line or existing duplication needs this layer? What does this change leave behind? | Interfaces with one implementation added "for later"; configuration nobody sets; generic helpers used once; wrappers that forward unchanged; a helper that near-duplicates one the repo already has; exports, configuration keys, fixtures, or docs still referring to behavior the change removed | Reuse of an existing abstraction the repo already has |
| C6 Refactoring | What pins the old behavior? | Restructuring with no tests covering the moved code; feature and restructuring in one diff with no way to tell which changed behavior; "cleanup" that changes outputs | Renames and moves covered by existing tests that still pass unchanged |

## Principles behind the criteria (adapted)

- **One decision lives in one place.** Duplicated knowledge, not duplicated text, is the
  problem. Two copies that must change together are a defect waiting for the second edit.
- **Ship the smallest edit that solves the problem.** Do not bolt a new requirement onto a
  design that cannot carry it, and do not rebuild what already works. If the honest answer
  is "this needs a different shape", say so, plan it in verifiable steps, and keep each step
  behavior-preserving or test-covered.
- **Check data where it enters; trust it inside.** Parse and validate outside data once at
  the boundary (request, file, message, env). Inside, the code works on validated values.
  Where the language supports it, make illegal values hard to construct; do not silence the
  compiler or type checker to get there.
- **Fail loudly on the way out.** A call to a dependency you do not control (network,
  provider API, database, filesystem) either succeeds or reports failure to its caller; it
  never swallows the error and returns a default that looks like success, and it has a
  timeout. What crosses the boundary outward (error messages, logs, telemetry) carries no
  secrets or personal data.
- **Keep business logic exercisable without the world.** A rule that can be called with
  plain values and returns a plain result is testable, reviewable, and movable. Match the
  repository's existing seam rather than introducing a new layering scheme.
- **Subtract before you add.** Before adding a branch, flag, option, or helper, search for
  the existing one and check whether it can be reused, removed, or generalized. Dead code
  is removed, not commented out, and a change that removes behavior also removes what
  referred to it.
- **Fix root causes.** Reproduce the defect, fix what causes it, and add the regression
  test. A guard that only hides the crash is not a fix and should be called out as such.
- **Refactor in three steps.** Pin what the code does (tests), change the structure, prove
  the behavior did not change (same tests pass, no new behavior slipped in).
- **Idempotence and shared state.** Operations that may run twice (retries, crashes halfway)
  should end in the same state. If two parts need the same mutable thing, allow one writer
  and make the structure enforce it; otherwise give each its own.

## What this standard deliberately does not require

- A maximum function or file length.
- A particular architecture (hexagonal, clean architecture, CQRS, repository pattern) or
  a particular test framework, ORM, or HTTP style. Use the repository's.
- Restructuring code that already matches the repository's conventions to match a
  different style, including naming, casing, module layout, or error-handling idiom.
- Rewriting working code because a different design would be "nicer" without a PRD
  requirement or a duplication that the rewrite removes.

## Writing a cleanliness finding

```
Location:    src/billing/invoice.ts:88-131 (computeTotals)
Issue:       The late-fee threshold (14 days) is hard-coded here and again in
             src/billing/reminders.ts:40; both must change together.  [C3]
Consequence: A future change to the grace period will be applied in one place and
             missed in the other; the two features will disagree silently.
Evidence:    grep -n "14" src/billing/*.ts shows both literals; no shared constant;
             no test covers the reminder threshold.
Tag:         Required (introduced by this change: reminders.ts is new)
```

A finding without a consequence line is not finished.
