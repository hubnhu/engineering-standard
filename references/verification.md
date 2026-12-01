# Verification: assessing V1 to V6

Adapted from the Superpowers `verification-before-completion` skill (see `sources.md`).
This file explains how to produce and judge evidence. It adds no criteria.

## The rule

No claim of status without fresh evidence from this task. If you did not run the command in
this task, after the last change, you cannot say it passes. "Should pass", "looks correct",
"the agent reported success", and a run from before the last edit are not evidence. Two
substitutes count, each labelled in the table: a hosted CI run you cite by workflow, run, and
tested SHA (write "Hosted CI passed for <SHA> (<run>); local test NOT RUN", and list both SHAs
when CI tested a merge commit), and a subagent's complete raw output under the rule in
SKILL.md, Working with subagents.

Before claiming any status: identify the command that proves the claim; run it completely;
read the full output and exit status; only then state the status, with the evidence.

## What each claim requires

| Claim | Requires | Not sufficient |
| --- | --- | --- |
| Tests pass | Test command output with 0 failures, exit 0, run after the last change | Earlier run; subset; "should pass" |
| Lint / type check clean | Tool output with 0 errors on the changed files and their dependents | Editor squiggles absent; partial file list |
| Build succeeds | Build command exit 0 | Lint passing; "compiles in my head" |
| Coverage is N% | Coverage report line, with the threshold source | A number remembered from before |
| Threshold met | The repository's tool enforces the threshold and exited 0; `checks.sh` does not enforce thresholds itself | Measured number above a threshold nobody enforces; exit 0 from a tool that only reports |
| Mutation score | Mutation tool report naming survivors | "tests are thorough" |
| Bug fixed | Regression test passes; the same test fails with the fix reverted (implementing) or would fail by inspection (reviewing) | Code changed |
| Regression test works | Red then green observed | Test passes once |
| Subagent finished | Diff inspected; checks rerun by you, or for a minutes-long check its complete raw output with a RESULT line whose revision and command you confirmed | Subagent says "done" |
| Requirement satisfied | Each requirement item checked against behavior and tests, gaps listed | Tests pass; coverage high |

## Statuses (V2)

- **PASSED**: command ran, exit 0, output confirms (0 failures, 0 errors).
- **FAILED**: command ran, non-zero exit or failing output. Quote the failing lines. Read
  the output before charging the change. A missing-module error ("cannot find module",
  `ModuleNotFoundError`) is an environment gap, reported as UNAVAILABLE with that reason,
  only when the copy's dependencies are not installed and the missing name is a third-party
  package the manifest declares. A missing project-internal module, or a package the change
  uses but does not declare, is FAILED, charged to the change when it introduced or worsened
  it (V6).
- **NOT RUN**: tool and configuration exist, but you did not run it. Give the reason
  (time, permission, needs a service, repo rules do not trigger it for this change,
  untrusted head). It is a verification gap only when the repository's rules require the
  check for this change.
- **UNAVAILABLE**: no tool, script, or configuration for this check exists in the
  repository, or it cannot execute in this environment (missing binary, no network,
  dependencies not installed). Say what is missing. Never substitute a manual
  read-through for the status PASSED.

## Binding evidence to code (V3)

Every result names the revision it ran against: commit SHA, plus `+dirty` when the working
tree had uncommitted changes. `scripts/checks.sh run <name>` prints this line for you:

```
RESULT name=test status=PASSED exit=0 rev=3f2a9c1+dirty cmd="npm test" at=2026-11-26T09:14:02Z
```

`rev` is the tree state after the check ran. When the check itself changed the tree, the
line also carries `tree_changed_by_check=yes`; that is a finding about the check and must be
explained in the report. Any edit after the run invalidates the result for that check.
Rerun the affected checks after the last change and report the final run only; do not
stack stale PASSED lines.

## Checks are not the requirement (V4)

After the checks table, walk the requirement source. For each item: met (which test or behavior shows it),
partially met (what is missing), not met, or ambiguous (the reading you assumed). A green
suite with an unmet requirement is an incomplete implementation or a rejecting review.
When the diff edits the spec, walk the base spec plus the PRD or request, and judge the
spec edit as part of the change.

## Never weaken to get green (V5)

Not allowed as a means to pass: deleting or skipping tests, loosening assertions, lowering
coverage or mutation thresholds, adding lint or type suppressions, widening timeouts to hide
flakiness, catching and ignoring errors. A test or threshold may legitimately change when
the requirement changes the behavior it pinned or the old test was wrong. Then the report states,
per change: what was changed, why the old expectation was incorrect or obsolete, and what
now protects the behavior. A reviewer treats an unexplained weakening as Required.

## Baseline (V6)

Where cheap, run the same checks on the base revision in an isolated copy. A check that
fails on base and head alike is pre-existing: report it, do not charge it to the change.
A check that passes on base and fails on head is introduced. When you cannot run the
baseline, say so and judge from the diff whether the failure is in changed code.

## Running a head under review

SKILL.md review step 2 decides the trust class and the evidence order. This section gives
the mechanics.

**Fetching.** Fetch without touching local branches:
`git fetch origin pull/<N>/head:refs/remotes/pr/<N>`, then
`git worktree add --detach <dir> pr/<N>` (or clone and check out the SHA). Do not use
`gh pr checkout` in a review: it creates and switches local branches. Confirm the
checked-out SHA equals the PR head SHA before any result is attributed to it. Remove the
worktree afterwards with `git worktree remove`.

**Dependencies in an isolated copy.** A worktree or clone has no `node_modules`, `.venv`,
or similar. For a trusted head, install as the repository documents. When the lockfile is
unchanged between base and head, you may instead reuse the main checkout's dependency
directory without modifying its packages (copy or clonefile; a symlink is acceptable for a
trusted head, knowing that tool caches such as `node_modules/.cache` write through it) and
say so; this is the path on hosts without network. For an untrusted head that step 2 allows
to run locally, never symlink the main checkout's dependencies into the copy; install with
lifecycle scripts disabled (`npm ci --ignore-scripts`, `pnpm install --ignore-scripts`, the
equivalent for other managers; for Python prefer `--only-binary=:all:`, since an sdist runs
its build backend) after the lockfile diff has been read. A lockfile or manifest change you
have not read is a reason to stop at CI evidence.

**Hosted CI as evidence.** A hosted runner that executes the head without secrets and with
a read-only token is a disposable sandbox. Fork runs are often gated behind maintainer
approval and show as awaiting approval or "action required": that is not a result. Ask the
maintainer to approve the run after you have read the diff of workflow files, manifests,
and scripts; then cite workflow, run, and tested SHA. When CI cannot be reached from your
environment, say so and report the check NOT RUN.

**In place** (trusted head only). Allowed when the working tree is the head under review:
`git rev-parse HEAD` equals the PR head SHA and no uncommitted change touches files the
checks read, or the review is of uncommitted local changes, which no worktree can
reproduce. A checked-out branch of the same name is not enough. Only for commands whose
write behavior you have confirmed (docs or configuration) touches nothing tracked and
nothing untracked outside ignored paths: tests, lint, type check, and a build whose output
directory is ignored all qualify. A step that writes tracked or non-ignored files
(installing dependencies into a tracked lockfile, updating snapshots, running a formatter,
generating committed files, a test that rewrites data files) is not done in place without
the user's explicit consent for that step: ask, naming the command and what it will write;
without consent report NOT RUN with that reason or move to an isolated copy. Record
`git status --porcelain` before and after as supporting evidence; `checks.sh` reports
`tree_changed_by_check=yes` when the tree differs after the check (tracked content,
untracked files, and the index; ignored paths such as build output are not compared).

**Disposable sandbox** (optional, strongest). A VM or container that holds only the head's
source, has no readable credentials, keychain, or agent sockets, cannot write to the
original repository or its Git metadata, and has network denied except for the dependency
sources a step needs. A host's built-in sandbox does not qualify by itself: it writes to
the working tree and reads host files.

## Reporting templates

Implementation report:

```
Checks (rev <sha>[+dirty]):
  build          PASSED   exit 0   "npm run build"
  lint           UNAVAILABLE       no lint script or config in repo
  typecheck      PASSED   exit 0   "npx tsc --noEmit"
  test           PASSED   exit 0   "npm test" (41 pass, 0 fail)
  e2e            NOT RUN           "npx playwright test"; repo runs it only for page changes; none here
  coverage       UNAVAILABLE       no coverage tool configured; manual case list below
  check_data     NOT RUN           unmapped script "npm run test:data-build"; no data file in this change
  mutation       UNAVAILABLE       no mutation tool; manual mutation check below
Requirements:
  1. <item>  met      tests/x.test.ts "rejects ... when ..."
  2. <item>  partial  boundary case <...> not covered; see ambiguity A1
Ambiguities resolved by assumption: A1 ...
Changed tests/thresholds and justification: none
```

Repo-specific rows (`check_data`) come from `.engineering-standard.conf`, or from the
"unmapped" scripts `checks.sh list` prints: each of those gets a row, run or NOT RUN with the
reason, so a script outside `npm test` is never silently skipped. A row the repository's
rules do not trigger for this change stays in the table as NOT RUN with that reason; it is
not a gap.

Review report: findings (location, issue, consequence, evidence, tag), then the same checks
table run on head (and base when available), then the requirement walk, then the verdict.

In proportion to the change: a documentation, comment, or few-line configuration change
reports the checks it ran and the requirement line, and names what it did not verify. The
full template is for changes that touch behavior.

## Red flags in your own wording

"should", "probably", "seems to", "I'm confident", "done!" before the run; trusting a
subagent's report; a partial run extrapolated to the whole; being tired of the task. Any
of these means: run the check, read the output, then write.
