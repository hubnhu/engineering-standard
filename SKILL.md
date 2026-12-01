---
name: engineering-standard
description: One shared engineering standard for implementing, modifying, refactoring, and reviewing code and tests against a PRD or spec. Use when asked to implement a feature from a PRD, change or refactor existing code, add or fix tests, or review a PR, diff, or branch for maintainability, test quality, and verification evidence. The task decides whether you build or review; the acceptance criteria are the same either way.
license: MIT. Adapts MIT-licensed material from unclebob/ub-mode and obra/superpowers; see LICENSE-NOTICES.md and references/sources.md.
metadata:
  version: "1.4.0"
  author: hubnhu
  sources: references/sources.md
---

# Engineering standard

Never silently switch task: a review changes no submitted files; an implementation does
not grade someone else's work. The criteria serve a test suite that keeps regressions from
coming back and a codebase that stays maintainable as agents write more of it. The user
performs acceptance testing (UAT); do not claim it.

## Before any task

1. Read the repository's own instructions (CLAUDE.md, AGENTS.md, CONTRIBUTING, docs they
   point to). Its API, database, framework, tooling, and style conventions win over any
   preference in this skill. Judge code by consistency with the repository, not by taste;
   different-but-consistent project conventions are never findings. A test-design habit
   is not such a convention: the T criteria still apply to it, and a pre-existing pattern
   the change extends is reported once, as Optional, with the harm it causes.
2. Decide which checks this change needs. The repository's instructions and CI (which
   commands for which kind of change) come first; then run `scripts/checks.sh list` from
   this skill's directory, with the repository root as the working directory, to find what
   else is configured and what is missing. `checks.sh --help` covers the per-repo override
   file `.engineering-standard.conf`, where commands, thresholds, and repo-specific checks
   (`check_<name>=<command>`) live, never in this skill. For an untrusted head, `list`
   executes project code and runs only where review step 2 allows execution. `list` ends
   with the check-like scripts it found but mapped to no row (`test:*`, `check:*`, `e2e`,
   Makefile targets); decide for each whether this change needs it, and either run it as a
   declared check or put it in the table as NOT RUN with the reason. A conditional
   or slow check the repo's rules do not trigger for this change is listed as NOT RUN with
   that reason and is not a verification gap; a check the repo lacks is reported only when
   its absence affects the conclusion, is never claimed as run, and is never added to the
   repository unless the task asks for it.
3. Establish the requirement source: a PRD or spec for new behavior; the reproduction
   steps and expected result for a defect; the current observable behavior for a pure
   refactor; the user's request when nothing else exists. Say which one you are using.
   When the change itself edits the spec (repositories that keep the spec as current
   state), the input is the base revision's spec plus the PRD or request; the edited spec
   is output under review. A requirement source you cannot reach is reported as
   UNAVAILABLE, and the walk uses what you have. Write down material ambiguities (readings
   that change what you would build or accept). Implementing: stop and ask when one
   touches a public contract, data format, security, or a breaking change; otherwise state
   the assumption and continue. Reviewing: never stop; record each as an ambiguity finding
   with the reading the change took, and finish the review. Note what is out of scope.
4. Read `references/code-cleanliness.md` before judging or restructuring design,
   `references/test-quality.md` before writing or judging tests, and
   `references/verification.md` before running checks in a review or writing the report.
   They explain the criteria below and add none.

## Acceptance criteria (the single authoritative list)

Each criterion is judged on the change at hand. Pre-existing problems are reported as
such and are not held against the change unless it makes them worse.

### Code cleanliness (details: references/code-cleanliness.md)

- **C1 Responsibilities.** Each module, class, or function has a stateable purpose, and
  concerns that change for different reasons (I/O, business rules, presentation,
  persistence) are not tangled in one unit.
- **C2 Control flow.** A reader can follow the path through the code without holding
  more state than the task needs; nesting, flags, and special cases are proportionate
  to the problem.
- **C3 One owner per rule.** Each business rule, constant, or validation has one owner in
  production code; production copies that must change together do not exist, or are
  removed by the change. A test stating the rule's value as a literal is T2's independent
  expectation, not a copy.
- **C4 Boundaries.** Outside data is checked where it enters; calls out to external
  dependencies handle failure and timeout explicitly and never report success when the
  call failed; errors and logs that cross a boundary carry no secrets or sensitive
  data. Business logic can be exercised without network, filesystem, clock, or UI, or
  the repo has an equivalent established seam.
- **C5 Abstractions earn their place.** New indirection, configuration, or generality
  answers a stated requirement or an existing duplication; speculative flexibility is
  removed, and so is what the change leaves unreferenced: exports, configuration keys,
  fixtures, and documentation of behavior the change removed.
- **C6 Refactoring preserves behavior.** Structural changes are covered by tests that
  pin the behavior before and after; the change does not mix an unrelated restructuring
  with the feature.

Every cleanliness finding names the concrete maintenance problem it causes; none rests on
function length, a preferred architecture pattern, or restyling code that already matches
the repository.

### Test quality (details: references/test-quality.md)

- **T1 Observable behavior.** Tests call the code the way its user does and assert the
  result that user would see; they do not assert private structure or source text.
- **T2 Independent expectations.** Expected values are independent of the implementation:
  literals, hand-checked fixtures, or a relation the requirement states between input and
  output. They are never computed by the code under test or its helpers.
- **T3 Case coverage.** Each required behavior has its normal case, and the boundary,
  failure, and state-transition cases that matter for it; missing cases are named.
- **T4 Regressions.** Every reproducible defect fixed by the change has a test that
  fails without the fix.
- **T5 Boundaries integrated.** Important component boundaries (API contract, database
  queries, serialization, framework integration) have tests that exercise the real
  boundary, within the repo's existing test tiers.
- **T6 Honest doubles.** Mocks replace only slow or external dependencies, never the
  behavior being verified. No assertion checks that a mock exists or returns the canned
  value it was given; outbound calls are asserted only when that external interaction
  (recipient, arguments, count, order) is itself the contract. Doubles mirror real data.
- **T7 Refactor-tolerant.** Tests survive internal restructuring that keeps behavior,
  and fail on behavior changes; a test that only fails on redesign is a change detector.
- **T8 Repeatable and diagnostic.** Tests pass deterministically in isolation and in
  any order; a failure message says which behavior broke and with what values.

Reject tests with no meaningful assertion, tests that exist to raise coverage, and
rejection tests that accept any failure where a specific reason is the behavior. Before
finishing or signing off, run the mutation check in `references/test-quality.md` with the
repository's tool where it has one, manually otherwise. Reviews judge the resulting tests
and evidence, never the author's commit sequence.

### Verification (details: references/verification.md)

- **V1 Evidence per claim.** Every statement that a build, test, lint, type check,
  coverage, or analysis passed cites the command, its exit status, and the key output
  line, from a run you performed in this task. Two substitutes are allowed, each named as
  such in the table: a hosted CI run cited by workflow, run, and tested SHA ("Hosted CI
  passed for <SHA> (<run>); local test NOT RUN"), and a subagent's complete raw output
  under the rule in Working with subagents. A threshold counts as met only when the
  repository's tool enforced it by exit status; otherwise report the number as unenforced.
- **V2 Four statuses.** Each check is reported as PASSED, FAILED, NOT RUN (available, not
  executed, with reason), or UNAVAILABLE (tool or config missing, with what is missing).
- **V3 Bound to a revision.** Each result names the commit (and whether the tree was
  dirty) it ran against; a change after the run invalidates the result until rerun.
- **V4 Tests are not the requirement.** Passing tests and coverage numbers are evidence,
  not acceptance. The requirement source is checked item by item, in proportion to its
  form (a formal PRD line by line, a one-line request against that line), and gaps are
  listed.
- **V5 No weakening for green.** Tests, assertions, thresholds, lint rules, and type
  settings are not loosened, skipped, or suppressed to obtain a pass. A legitimate
  change to a test or threshold states its technical justification in the report.
- **V6 Baseline separation.** Failures that exist on the base revision are reported as
  pre-existing; the change is accountable for what it introduces or worsens.

## Implementing

1. Map each required behavior to the code that will own it and to the tests that will
   prove it. Before writing a new helper, validation, error wrapper, or configuration
   reader, search the repository for the existing one and reuse it; a near-duplicate is a
   C3 or C5 finding against your own change. Prefer the smallest change that satisfies
   the requirement inside the repo's existing structure; redesign only when bolting on
   would violate C1 to C5, and say so.
2. For each behavior: failing test first where practical, watched failing for the expected
   reason; then the minimal change that passes; then refactor with the suite green. Fix
   root causes; a guard that hides a symptom is not a fix.
3. After the last edit, run the checks chosen in Before any task step 2, with
   `scripts/checks.sh run <name>` or the repo's own commands, and report with the
   implementation template in `references/verification.md`: checks under V1 to V3,
   criteria C1 to V6, requirement items with their status, assumptions made, and any
   changed test or threshold with its justification. Report in proportion to the change:
   a documentation, comment, or few-line configuration change lists the checks it ran and
   the requirement line it satisfies, not the full template.
4. Do not commit, push, open PRs, or post comments unless the user's request or the
   repository's instructions say so. Never push to the main branch as part of a task.

## Reviewing

1. Identify the base and head revisions (PR base branch and head SHA, or the merge-base
   of the branch with its target) and fetch the head as `references/verification.md`
   describes, never with `gh pr checkout`. Review the diff `base...head` plus the
   surrounding code the diff touches or depends on. Read manifests, lockfiles, scripts,
   install hooks, and CI configuration in the diff first: they decide whether a hosted CI
   run can be approved and whether dependencies may be installed. They do not decide
   whether the head may run on this machine; step 2 does.
2. Decide where the head may execute. Leave the contributor's branch, working tree, and
   commits unchanged; edit nothing in the submission and propose changes in findings.
   Commands and conditions: `references/verification.md`, "Running a head under review".
   - **Trust.** A head from a fork or an unknown author is untrusted unless the user names
     the author as trusted in the task. Trust granted for local execution applies to the
     reviewed head SHA; reassess when the head changes. A trusted head runs in an isolated copy by default
     (the only way to run base for V6), or in place under the conditions in
     `verification.md`.
   - **Untrusted head: evidence in this order.** (a) The repository's hosted CI, when it
     runs the head without secrets and with a read-only token: where the run is gated,
     ask the maintainer to approve it; cite the workflow, the run, and the SHA it tested
     (both SHAs when CI tested a merge commit). (b) An isolated copy on this machine.
     Tests, builds, and lint execute the head's source, tests, fixtures, and tool
     configuration, so disabling install scripts protects only the install step. Run
     locally only after you have read the entire `base...head` diff line by line (source,
     tests, configuration, build scripts and macros, fixtures) and found no process
     spawn, network call, file access outside the copy, or credential read that the
     change does not need, and no binary, generated, minified, or otherwise unreadable
     content. A diff too large to read that way stops at (a) or (c). Dependencies install
     with lifecycle scripts disabled. The host must hold no production credentials, and
     remember what a developer machine does hold: SSH keys, VCS tokens, a keychain, other
     repositories. A disposable VM or container without credentials or network removes
     that exposure and is preferred where available, not a precondition. (c) Static
     review: every local check NOT RUN with "untrusted head, not run locally", CI absent
     or gated noted as such. Findings are given now: a Required finding makes the
     verdict "accept with required changes" or "reject" whatever the execution evidence;
     "accept pending execution evidence" is only for a static review with nothing
     blocking. Update the verdict when CI results arrive.
   - A host's built-in sandbox ("workspace-write", "network disabled") does not change the
     trust class: it still writes to the working tree and reads host files.
3. Cover, in this order: requirement conformance and ambiguities; test quality (T1 to T8);
   maintainability (C1 to C6); verification (V1 to V6, including running the checks
   yourself where step 2 allows, and on base where cheap for V6).
4. Each finding gives **location** (file:line or symbol), **issue**, **consequence**
   (the maintenance or correctness problem), and **evidence** (the code, test output,
   or requirement text that supports it). Tag each as one of:
   - **Required**: blocks acceptance (requirement unmet, criterion violated with concrete harm).
   - **Optional**: would improve the change; acceptance does not depend on it.
   - **Verification gap**: a claim without evidence, or a check the repo's rules require
     for this change that is NOT RUN or UNAVAILABLE.
5. Finish with a verdict (accept, accept with required changes, accept pending execution
   evidence, or reject), the check table (V2), and the requirement items with their
   status. Report in proportion to the change, as in Implementing step 3.

## Working with subagents

A subagent does not inherit this skill and does not know where it lives. Resolve this
skill's directory to an absolute path (a personal install is
`~/.claude/skills/engineering-standard`, a project install `<repo>/.claude/skills/engineering-standard`)
and put that path in the delegation message:
read `SKILL.md` and the relevant `references/*.md` there and apply the acceptance
criteria. Name the requirement source, the revisions, and the checks table. Verify a
subagent's claims against the diff and your own check runs (V1), not its report. For a
check that takes minutes, you may instead take the subagent's complete raw output with its
RESULT line, confirm the revision and command match what you would run, and mark that row
"run by subagent" in the table; a summary without the output is never evidence.

Sources, revisions, and license notices: `references/sources.md`, `LICENSE-NOTICES.md`.
