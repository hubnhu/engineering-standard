# Sources, revisions, and adaptations

The guidance in this skill adapts the material below. The upstream documents were read at
the revisions listed and the essential content was rewritten into `SKILL.md` and the
reference files, so normal use of this skill never needs to fetch them. Upstream text is
source material, not authority: where it conflicted with this skill's request (one shared
standard, repository conventions win, no automatic pushes), this skill wins.

| Source | URL | Revision read (2026-11-26) | License |
| --- | --- | --- | --- |
| Claude Code skills documentation | https://code.claude.com/docs/en/skills (Markdown at `/docs/en/skills.md`) | Live page, fetched 2026-11-26; documents Claude Code 2.1.x | Anthropic documentation |
| Uncle Bob's `ub-mode` principles | https://github.com/unclebob/ub-mode/blob/master/SKILL.md | commit `7d7720cd7a1c51863c32a028f6e987d233bc2ad6` (2026-10-25) | MIT, Copyright (c) 2026 Robert C. Martin |
| Superpowers: writing good tests | https://github.com/obra/superpowers/blob/main/skills/test-driven-development/writing-good-tests.md | commit `caa1826cbadeb88f88c7ad7b3f66178cba01e57d` (2026-07-24) | MIT, Copyright (c) 2025 Jesse Vincent |
| Superpowers: verification before completion | https://github.com/obra/superpowers/blob/main/skills/verification-before-completion/SKILL.md | commit `3be5aad3dd2400ef23b15680969f4bcd3b6d7b8b` (2026-07-24) | MIT, Copyright (c) 2025 Jesse Vincent |

Full license texts are in `../LICENSE-NOTICES.md`.

## What was taken, changed, and dropped

### From the Claude Code skills documentation

Used: `SKILL.md` layout, frontmatter fields, personal (`~/.claude/skills/`) versus project
(`.claude/skills/`) locations, symlinked skill folders, supporting files loaded on demand,
the note that subagents do not inherit skills, and the Agent Skills spec subset of
frontmatter (`name`, `description`, `license`, `metadata`) so the skill also loads outside
Claude Code (Codex reads the same spec from `$CODEX_HOME/skills`). Not used: `context: fork`,
`paths`, hooks, and other Claude-Code-only fields, to keep the skill portable.

### From `ub-mode`

Kept (rewritten into C1 to C6 and `code-cleanliness.md`): one decision in one place;
smallest edit that solves the problem; redesign instead of bolting on; check data where it
enters and trust it inside; business logic as a pure, testable unit; make illegal values
hard to write without silencing the type checker; idempotent operations and one writer for
shared state; subtract before you add; fix root causes (a guard that hides the crash is not
a fix); test behavior not implementation; refactoring as pin, change, prove; sequence work
into verifiable units.

Changed: the tool-specific steps (`crapper`, `dryer`, `mutator` with fixed thresholds such
as CRAP under 10 and duplication rank 0.8) became "use the complexity, duplication, and
mutation tools the repository already has, with thresholds configured per repository", via
`scripts/checks.sh` and `.engineering-standard.conf`. TDD became "failing test first where
practical" when implementing, with reviews judging results rather than history.

Dropped: the "Practice" section (keep a log, guard the context window, worktree cleanup,
and "commit often ... push to the main line at the end"), because this skill must not
commit or push, and workflow belongs to the harness; "Attack the premise" and "Build the
lever", which are working-method advice rather than acceptance criteria; the glossary
requirement; the `/ub-mode` trigger.

### From Superpowers `writing-good-tests.md`

Kept (rewritten into T1 to T8 and `test-quality.md`): name the break; derive expectations
independently (mirror assertions); no change detectors; behavior not text; your code not the
framework; the mock earns no assertions; mock at the right level; specific doubles; mirror
real data completely; production classes carry production methods only; prefer real
components over complex mocks; the mutation check; the warning-signs list.

Added by this skill's request: explicit normal/boundary/failure/state-transition coverage,
regression tests for reproducible defects, integration tests at important boundaries,
repeatability and diagnostic failure messages, refactor tolerance, and the rule that reviews
do not require proof of the author's TDD sequence.

Dropped: references to other Superpowers skills (`superpowers:writing-skills`), the
"human partner" phrasing, and TypeScript/vitest-specific examples beyond one illustrative
snippet.

### From Superpowers `verification-before-completion`

Kept (rewritten into V1 to V6 and `verification.md`): evidence before claims; identify the
command, run it fully, read the output, then claim; the claim-versus-evidence table;
red-flag wording; red-green verification of regression tests; verify subagent work from the
diff; requirements checked line by line rather than inferred from green tests.

Added by this skill's request: the four statuses PASSED / FAILED / NOT RUN / UNAVAILABLE,
binding results to a revision and dirty flag, rerunning after invalidating changes,
baseline separation of pre-existing failures, and the prohibition on weakening tests or
thresholds without a stated technical justification.

Dropped: the "Iron Law" and "lying" framing, the exhaustion/rationalization table, and the
instruction that the rule applies before committing or creating PRs (this skill does
neither on its own).
