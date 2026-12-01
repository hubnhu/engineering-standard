# engineering-standard

One engineering standard for two jobs: implementing a change from a PRD, spec, or request,
and reviewing a PR, diff, or branch. The acceptance criteria are the same either way:
cleanliness (C1 to C6), test quality (T1 to T8), and verification evidence (V1 to V6). The
task decides whether the agent builds or reviews; the standard does not change.

It is an [Agent Skill](https://code.claude.com/docs/en/skills): a `SKILL.md` the agent
loads when the task matches, reference files it reads on demand, and a script that
discovers and runs a repository's checks with evidence lines. It is language and framework
agnostic and carries no project-specific rules; a repository adds its own in a small
override file.

## Install

Clone once, then point each host at the folder.

```bash
git clone https://github.com/hubnhu/engineering-standard.git ~/.claude/skills/engineering-standard
```

| Host | Where it looks | How |
| --- | --- | --- |
| Claude Code, personal (all your projects) | `~/.claude/skills/` | the clone above is enough |
| Claude Code, one project (everyone who checks it out) | `<repo>/.claude/skills/` | clone or submodule there instead |
| Codex | `$CODEX_HOME/skills/` (default `~/.codex/skills/`) | `ln -s ~/.claude/skills/engineering-standard ~/.codex/skills/engineering-standard` |
| Other hosts that read the Agent Skills layout | their skills directory | symlink the same folder |

Requirements: bash 3.2 or later (macOS `/bin/bash` works), git, and whatever the project's
own checks need. The script installs nothing.

Update with `git pull` in the clone. The version is `metadata.version` in `SKILL.md`.

## Use

The skill triggers on its own for requests like "implement this PRD", "add tests for",
"refactor", or "review PR 42". To force it in Claude Code: `/engineering-standard <task>`.

What the agent does with it:

- Reads the repository's conventions first; they win over the skill's preferences.
- Runs `scripts/checks.sh list` to see which checks exist, which are missing, and which
  scripts look like checks but are not wired into any of them.
- Implements test-first or reviews the diff against the requirement source, then reports
  each check as PASSED, FAILED, NOT RUN, or UNAVAILABLE, bound to a commit SHA.
- In a review, decides where an untrusted head (fork PR) may execute: hosted CI first, a
  local isolated copy only after reading the whole diff, otherwise static review with the
  verdict "accept pending execution evidence". Approving gated CI runs and granting trust
  are maintainer decisions; a contributor using the skill on someone else's PR stops at
  static review by design.

## Per-repository configuration

Optional `.engineering-standard.conf` in the repository root, one `KEY=VALUE` per line:

```
# replace a discovered command
test=npm run test:unit
# declare a check deliberately absent
mutation=-
# add a repository-specific check
check_data_build=npm run test:data-build
# record thresholds (the repo's own tool must enforce them)
coverage_threshold=90
```

`scripts/checks.sh --help` lists every key. Project rules belong in this file or the
project's own instructions, never in the skill.

## Layout

```
SKILL.md                       the standard: criteria, implementing flow, reviewing flow
references/code-cleanliness.md how to judge C1 to C6
references/test-quality.md     how to judge T1 to T8, tests to reject, mutation check
references/verification.md     evidence rules, statuses, running a head under review, templates
references/sources.md          what was adapted from where, at which revision
scripts/checks.sh              discover and run checks; prints RESULT lines
LICENSE, LICENSE-NOTICES.md    MIT; notices for the adapted material
```

## Contributing

Open an issue or PR. Keep the skill generic: a rule that only one project needs goes in
that project's `.engineering-standard.conf`. Changes to `scripts/checks.sh` should keep bash
3.2 compatibility and include the repro that motivated them.

## Credits

The cleanliness criteria adapt Robert C. Martin's
[ub-mode](https://github.com/unclebob/ub-mode) principles. The test-quality and
verification criteria adapt Jesse Vincent's
[Superpowers](https://github.com/obra/superpowers) skills `writing-good-tests` and
`verification-before-completion`. Both are MIT-licensed; their notices are reproduced in
`LICENSE-NOTICES.md`, and `references/sources.md` records what was kept, changed, and
dropped, at which upstream revision.

## License

MIT, Copyright (c) 2026 hubnhu. See `LICENSE` and `LICENSE-NOTICES.md`.
