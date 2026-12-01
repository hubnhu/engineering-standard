#!/usr/bin/env bash
# checks.sh: discover a repository's quality checks and run them with evidence lines.
#
#   checks.sh list [DIR]            print the checks found for the repo at DIR (default .)
#   checks.sh run NAME... [-C DIR]  run the named checks; print one RESULT line per check
#   checks.sh --help                this text and the override-file format
#
# Discovery reads package.json scripts/devDependencies, pyproject.toml / setup.cfg /
# pytest.ini / tox.ini, Makefile targets, Cargo.toml, go.mod, and CI workflow files.
# It never installs or adds tools. A check with no tool is reported as "unavailable".
# "list" reads repository configuration and probes available tools. A probe may
# start a project-local interpreter or load code from the project environment.
# "run" executes the configured checks. For an untrusted head, run both commands
# only where the review's execution rules allow (SKILL.md, Reviewing step 2).
#
# Override file: .engineering-standard.conf in the repo root, one KEY=VALUE per line.
# Keys: build lint typecheck test e2e coverage complexity duplication dependencies mutation
#       check_<name>  (a repo-specific check, e.g. check_data_build=npm run test:data-build;
#                      <name> is lowercase letters, digits, underscore)
#       mutation_targets coverage_threshold mutation_threshold
# A command value replaces the discovered command. The value "-" marks a check as
# deliberately absent for this repo (reported as "none (declared)"). Lines whose first
# non-space character is # are ignored; a # inside a value is part of the command.
# Values are run with "sh -c" from the repo root with CI=1 set unless CI already is.
# Thresholds are recorded on the RESULT line but not enforced: the repo's own tool must
# fail on breach for a threshold to count as met. mutation_targets is recorded on the
# list output only and is not passed to any tool: put the targets in the mutation command.
# "list" ends with the scripts and Makefile targets that look like checks (test, lint, check,
# e2e, verify, ...) but match no row: each is a decision for the task, never silently skipped.
# RESULT lines report the revision after the check ran; tree_changed_by_check=yes marks a
# check that modified the working tree (tracked content, index, or untracked non-ignored
# files; compared by content, so it fires even when the tree was already dirty).
set -u

CHECKS="build lint typecheck test e2e coverage complexity duplication dependencies mutation"
CUSTOM=""   # check_<name> entries from the override file, in file order
# State lives in CMD_<name> / SRC_<name> variables (bash 3.2 has no associative arrays).
cmd_of() { eval "printf '%s' \"\${CMD_$1:-}\""; }
src_of() { eval "printf '%s' \"\${SRC_$1:-}\""; }

usage() { awk 'NR>1 && !/^#/ {exit} NR>1 {sub(/^# ?/, ""); print}' "$0"; }
valid_name() { case " $CHECKS $CUSTOM coverage_threshold mutation_threshold mutation_targets " in *" $1 "*) return 0;; *) return 1;; esac; }

have_script() { # $1 = package.json path, $2 = script name
  node -e 'const p=require(process.argv[1]);process.exit(p.scripts&&p.scripts[process.argv[2]]?0:1)' "$1" "$2" 2>/dev/null
}
has_dep() { # $1 = package.json path, $2 = dependency name
  node -e 'const p=require(process.argv[1]);const d={...(p.dependencies||{}),...(p.devDependencies||{})};process.exit(d[process.argv[2]]?0:1)' "$1" "$2" 2>/dev/null
}
set_check() { # name cmd source  (first discovery wins; overrides applied later)
  [ -n "$(cmd_of "$1")" ] && return 0
  eval "CMD_$1=\$2; SRC_$1=\$3"
}
force_check() { eval "CMD_$1=\$2; SRC_$1=\$3"; }

# Python config files that exist, as an array (paths may contain spaces).
CFGS=()
collect_cfgs() {
  local dir="$1" f; CFGS=()
  for f in "$dir/pyproject.toml" "$dir/setup.cfg" "$dir/pytest.ini" "$dir/tox.ini" "$dir"/requirements*.txt; do
    [ -f "$f" ] && CFGS+=("$f")
  done
}
cfg_has() { # $1 = regex, remaining = extra files to search
  local re="$1"; shift
  [ ${#CFGS[@]} -eq 0 ] && [ $# -eq 0 ] && return 1
  grep -Eqs "$re" ${CFGS[@]+"${CFGS[@]}"} "$@" 2>/dev/null
}

discover() {
  local dir="$1" pj="$1/package.json" py="$1/pyproject.toml"
  # --- Makefile targets first: they usually wrap the right env and flags --------------
  if [ -f "$dir/Makefile" ]; then
    for t in build lint test e2e coverage typecheck; do
      grep -Eq "^$t:" "$dir/Makefile" && set_check "$t" "make $t" "Makefile target"
    done
  fi
  # --- Node / JavaScript / TypeScript -------------------------------------------
  if [ -f "$pj" ] && command -v node >/dev/null 2>&1; then
    local run="npm run"; [ -f "$dir/pnpm-lock.yaml" ] && run="pnpm run"; [ -f "$dir/yarn.lock" ] && run="yarn"; { [ -f "$dir/bun.lock" ] || [ -f "$dir/bun.lockb" ]; } && run="bun run"
    for s in build; do have_script "$pj" "$s" && set_check build "$run $s" "package.json scripts.$s"; done
    for s in lint eslint; do have_script "$pj" "$s" && set_check lint "$run $s" "package.json scripts.$s"; done
    for s in typecheck type-check types tsc; do have_script "$pj" "$s" && set_check typecheck "$run $s" "package.json scripts.$s"; done
    # "check" is ambiguous (often lint/format); count it as typecheck only in a TypeScript project.
    [ -z "$(cmd_of typecheck)" ] && has_dep "$pj" typescript && have_script "$pj" check && set_check typecheck "$run check" "package.json scripts.check (typescript project)"
    [ -z "$(cmd_of typecheck)" ] && [ -f "$dir/tsconfig.json" ] && has_dep "$pj" typescript && set_check typecheck "npx tsc --noEmit" "tsconfig.json + typescript dependency"
    for s in test "test:unit"; do have_script "$pj" "$s" && set_check test "$run $s" "package.json scripts.$s"; done
    for s in e2e "test:e2e" "test:browser" "test:ui"; do have_script "$pj" "$s" && set_check e2e "$run $s" "package.json scripts.$s"; done
    [ -z "$(cmd_of e2e)" ] && has_dep "$pj" @playwright/test && set_check e2e "npx playwright test" "@playwright/test dependency"
    [ -z "$(cmd_of e2e)" ] && has_dep "$pj" cypress && set_check e2e "npx cypress run" "cypress dependency"
    for s in coverage "test:coverage" "test:cov"; do have_script "$pj" "$s" && set_check coverage "$run $s" "package.json scripts.$s"; done
    if [ -z "$(cmd_of coverage)" ]; then
      has_dep "$pj" vitest && { has_dep "$pj" @vitest/coverage-v8 || has_dep "$pj" @vitest/coverage-istanbul; } && set_check coverage "npx vitest run --coverage" "vitest + coverage provider dependency"
      has_dep "$pj" jest && set_check coverage "npx jest --coverage" "jest dependency"
      has_dep "$pj" c8 && [ -n "$(cmd_of test)" ] && set_check coverage "npx c8 $(cmd_of test)" "c8 dependency"
    fi
    for s in mutation "test:mutation" stryker; do have_script "$pj" "$s" && set_check mutation "$run $s" "package.json scripts.$s"; done
    has_dep "$pj" @stryker-mutator/core && set_check mutation "npx stryker run" "@stryker-mutator/core dependency"
    has_dep "$pj" jscpd && set_check duplication "npx jscpd ." "jscpd dependency"
    has_dep "$pj" knip && set_check dependencies "npx knip" "knip dependency"
    has_dep "$pj" dependency-cruiser && set_check dependencies "npx depcruise --validate src" "dependency-cruiser dependency"
    has_dep "$pj" madge && set_check dependencies "npx madge --circular ." "madge dependency"
    if [ -z "$(cmd_of complexity)" ] && has_dep "$pj" eslint && grep -rqs "complexity" "$dir"/eslint.config.* "$dir"/.eslintrc* 2>/dev/null; then
      local lintcmd; lintcmd="$(cmd_of lint)"; set_check complexity "${lintcmd:-npx eslint .}" "eslint complexity rule in config"
    fi
    [ -z "$(cmd_of lint)" ] && has_dep "$pj" eslint && set_check lint "npx eslint ." "eslint dependency"
    [ -z "$(cmd_of lint)" ] && has_dep "$pj" biome && set_check lint "npx biome check ." "biome dependency"
  fi
  # --- Python ------------------------------------------------------------------------
  collect_cfgs "$dir"
  if [ ${#CFGS[@]} -gt 0 ]; then
    # uv run --no-sync and poetry run do not create or sync an environment; discovery never installs.
    # Commands use the repo-relative venv path (they run after cd "$dir", so a space in the path is harmless);
    # probes run from / with the absolute path, quoted.
    local pyrun="" pyexe=""; [ -x "$dir/.venv/bin/python" ] && { pyrun="./.venv/bin/python -m "; pyexe="$dir/.venv/bin/python"; }; [ -z "$pyrun" ] && [ -f "$dir/uv.lock" ] && pyrun="uv run --no-sync "; [ -z "$pyrun" ] && [ -f "$dir/poetry.lock" ] && pyrun="poetry run "
    pytest_probe() { if [ -n "$pyexe" ]; then (cd / && "$pyexe" -I -m pytest --version); else (cd / && ${pyrun:-python3 -m }pytest --version); fi >/dev/null 2>&1; }
    if cfg_has "pytest"; then set_check test "${pyrun}pytest" "pytest config"
    elif [ -d "$dir/tests" ] && pytest_probe; then set_check test "${pyrun}pytest" "tests/ directory + pytest importable"
    elif [ -d "$dir/tests" ]; then set_check test "${pyrun:-python3 -m }unittest discover" "tests/ directory, no pytest"; fi
    cfg_has "pytest-cov|pytest_cov|\[tool\.coverage" && set_check coverage "${pyrun}pytest --cov" "pytest-cov / [tool.coverage]"
    cfg_has "\[tool\.ruff|^ruff" && set_check lint "${pyrun}ruff check ." "ruff config"
    cfg_has "\[tool\.ruff|^ruff" && cfg_has "max-complexity|C901" "$dir/.ruff.toml" "$dir/ruff.toml" && set_check complexity "${pyrun}ruff check --select C901 ." "ruff mccabe (C901) config"
    cfg_has "flake8" "$dir/.flake8" && set_check lint "${pyrun}flake8" "flake8 config"
    cfg_has "pylint" "$dir/.pylintrc" && set_check lint "${pyrun}pylint ." "pylint config"
    cfg_has "\[tool\.mypy|^mypy" "$dir/mypy.ini" && set_check typecheck "${pyrun}mypy ." "mypy config"
    cfg_has "\[tool\.pyright|pyright" "$dir/pyrightconfig.json" && set_check typecheck "${pyrun}pyright" "pyright config"
    cfg_has "mutmut" && set_check mutation "${pyrun}mutmut run" "mutmut config"
    # cosmic-ray needs an init'd session; it cannot be run from one discovered command. Declare it in .engineering-standard.conf.
    cfg_has "cosmic.ray|cosmic_ray" && [ -z "$(cmd_of mutation)" ] && echo "note: cosmic-ray configured; set mutation=<command> in .engineering-standard.conf to run it" >&2
    cfg_has "radon" && set_check complexity "${pyrun}radon cc -s -a ." "radon dependency"
    cfg_has "import-linter|importlinter" && set_check dependencies "${pyrun}lint-imports" "import-linter config"
    [ -f "$py" ] && grep -Eqs "\[build-system\]" "$py" && set_check build "${pyrun:-python3 -m }build" "pyproject [build-system]"
  fi
  # --- Rust / Go ---------------------------------------------------------------------
  if [ -f "$dir/Cargo.toml" ]; then
    set_check build "cargo build" "Cargo.toml"; set_check test "cargo test" "Cargo.toml"
    cargo clippy --version >/dev/null 2>&1 && set_check lint "cargo clippy -- -D warnings" "Cargo.toml (clippy installed)"
    command -v cargo-mutants >/dev/null 2>&1 && set_check mutation "cargo mutants" "cargo-mutants installed"
    command -v cargo-tarpaulin >/dev/null 2>&1 && set_check coverage "cargo tarpaulin" "cargo-tarpaulin installed"
  fi
  if [ -f "$dir/go.mod" ]; then
    set_check build "go build ./..." "go.mod"; set_check test "go test ./..." "go.mod"; set_check lint "go vet ./..." "go.mod (vet)"
    set_check coverage "go test -cover ./..." "go.mod"
    command -v staticcheck >/dev/null 2>&1 && set_check lint "staticcheck ./..." "staticcheck installed"
    command -v gocyclo >/dev/null 2>&1 && set_check complexity "gocyclo -over 15 ." "gocyclo installed"
  fi
}

apply_overrides() {
  local f="$1/.engineering-standard.conf"; [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"; line="${line#"${line%%[![:space:]]*}"}"; [ -z "$line" ] && continue; case "$line" in \#*) continue;; esac
    case "$line" in *=*) ;; *) echo "warning: ignoring line without '=' in $f: $line" >&2; continue;; esac
    local key="${line%%=*}" val="${line#*=}"; key="${key%"${key##*[![:space:]]}"}"; val="${val#"${val%%[![:space:]]*}"}"; val="${val%"${val##*[![:space:]]}"}"
    case "$key" in
      build|lint|typecheck|test|e2e|coverage|complexity|duplication|dependencies|mutation)
        force_check "$key" "$val" ".engineering-standard.conf" ;;
      mutation_targets|coverage_threshold|mutation_threshold) force_check "$key" "$val" ".engineering-standard.conf" ;;
      check_*)
        local name="${key#check_}"
        case "$name" in
          "" | *[!a-z0-9_]* | [0-9_]*) echo "warning: invalid check name '$key' in $f (use check_<lowercase letters, digits, underscore>)" >&2 ;;
          *) case " $CUSTOM " in *" $key "*) ;; *) CUSTOM="$CUSTOM $key"; CUSTOM="${CUSTOM# }";; esac
             force_check "$key" "$val" ".engineering-standard.conf" ;;
        esac ;;
      *) echo "warning: unknown key '$key' in $f" >&2 ;;
    esac
  done < "$f"
}

first_word_exists() { # $1 = command, $2 = repo dir. Never triggers an install: "npx X" needs X in node_modules/.bin.
  local w="${1%% *}" rest="${1#* }"
  case "$w" in
    npx|pnpx) command -v "$w" >/dev/null 2>&1 || return 1
         rest="${rest# }"; [ "${rest%% *}" = "--no-install" ] && rest="${rest#--no-install }"
         [ -x "$2/node_modules/.bin/${rest%% *}" ] ;;
    uv|poetry) command -v "$w" >/dev/null 2>&1 ;;  # "uv run"/"poetry run" resolve the tool inside the managed env
    npm|pnpm|yarn|bun|make|sh|node|go|cargo) command -v "$w" >/dev/null 2>&1 ;;
    # Probe with -I (isolated mode): the repo's cwd is not on sys.path, so a planted module cannot run here.
    python3|python) command -v "$w" >/dev/null 2>&1 || return 1; set -- $rest; [ "$1" = "-m" ] && [ -n "${2:-}" ] && { (cd / && "$w" -I -c "import ${2%%.*}") >/dev/null 2>&1; return $?; }; return 0 ;;
    /*) [ -x "$w" ] || return 1; set -- $rest; [ "$1" = "-m" ] && [ -n "${2:-}" ] && { (cd / && "$w" -I -c "import ${2%%.*}") >/dev/null 2>&1; return $?; }; return 0 ;;
    ./*) [ -x "$2/$w" ] || return 1; w="$2/$w"; set -- $rest; [ "$1" = "-m" ] && [ -n "${2:-}" ] && { (cd / && "$w" -I -c "import ${2%%.*}") >/dev/null 2>&1; return $?; }; return 0 ;;
    *) command -v "$w" >/dev/null 2>&1 ;;
  esac
}
missing_reason() { # $1 = command, $2 = repo dir
  local w="${1%% *}" rest="${1#* }"; case "$w" in npx|pnpx) rest="${rest# }"; echo "'${rest%% *}' not installed in node_modules/.bin (not auto-installing)";; python3|python|/*|./*) { command -v "$w" >/dev/null 2>&1 || [ -x "$w" ] || [ -x "$2/$w" ]; } && { set -- $rest; echo "python module '${2:-?}' not importable with $w"; return; }; echo "'$w' not on PATH";; *) echo "'$w' not on PATH";; esac; }

# Dependency directories a fresh worktree or clone lacks; the tool is on PATH, the project's packages are not.
deps_note() { # $1 = repo dir; prints one line per missing dependency directory
  local dir="$1"
  [ -f "$dir/package.json" ] && [ ! -d "$dir/node_modules" ] && echo "note: node_modules missing; npm/pnpm/yarn/bun checks will fail until dependencies are installed (not auto-installing; see verification.md, Dependencies in an isolated copy)"
  if [ -f "$dir/pyproject.toml" ] || [ -f "$dir/requirements.txt" ]; then
    [ -d "$dir/.venv" ] || [ -f "$dir/uv.lock" ] || [ -f "$dir/poetry.lock" ] || echo "note: no .venv, uv.lock, or poetry.lock; python checks use whatever python3 is on PATH"
  fi
  return 0
}

# Scripts and Makefile targets that look like checks but are not the command of any row.
CHECKLIKE='test|spec|e2e|check|lint|verif|valid|typecheck|tsc|audit|cover|mutat|bench|smoke|playwright|cypress|vitest|jest|mocha|pytest|ruff|mypy'
mapped_cmds() { local c; for c in $CHECKS $CUSTOM; do cmd_of "$c"; printf '\n'; done; }
unmapped() { # $1 = repo dir
  local dir="$1" pj="$1/package.json" shown=0 line name body
  local run="npm run"; [ -f "$dir/pnpm-lock.yaml" ] && run="pnpm run"; [ -f "$dir/yarn.lock" ] && run="yarn"; { [ -f "$dir/bun.lock" ] || [ -f "$dir/bun.lockb" ]; } && run="bun run"
  local mapped; mapped="$(mapped_cmds)"
  if [ -f "$pj" ] && command -v node >/dev/null 2>&1; then
    while IFS=$'\t' read -r name body; do
      [ -z "$name" ] && continue
      printf '%s\n%s\n' "$name" "$body" | grep -Eiq "$CHECKLIKE" || continue
      case "$name" in dev|start|serve|preview|watch|deploy*|release*|publish*|prepare|postinstall|preinstall|format|fmt) continue;; esac
      printf '%s\n' "$mapped" | grep -Fxq "$run $name" && continue
      [ $shown -eq 0 ] && echo "unmapped: check-like scripts not run by any row above; for each, run it as a declared check (check_<name>= in .engineering-standard.conf) or report it NOT RUN with the reason"
      printf '   %-28s %s\n' "$run $name" "$(printf '%s' "$body" | cut -c1-70)"; shown=$((shown+1))
    done <<EOF2
$(node -e 'const p=require(process.argv[1]);for(const [k,v] of Object.entries(p.scripts||{}))console.log(k+"\t"+v)' "$pj" 2>/dev/null)
EOF2
  fi
  if [ -f "$dir/Makefile" ]; then
    while IFS= read -r name; do
      [ -z "$name" ] && continue
      printf '%s\n' "$name" | grep -Eiq "$CHECKLIKE" || continue
      printf '%s\n' "$mapped" | grep -Fxq "make $name" && continue
      [ $shown -eq 0 ] && echo "unmapped: check-like scripts not run by any row above; for each, run it as a declared check (check_<name>= in .engineering-standard.conf) or report it NOT RUN with the reason"
      printf '   %-28s %s\n' "make $name" "Makefile target"; shown=$((shown+1))
    done <<EOF2
$(grep -Eo '^[A-Za-z0-9_.-]+:' "$dir/Makefile" | tr -d ':' | sort -u)
EOF2
  fi
  return 0
}

ci_hint() {
  local dir="$1" f
  for f in "$dir"/.github/workflows/*.yml "$dir"/.github/workflows/*.yaml "$dir"/.gitlab-ci.yml; do
    [ -f "$f" ] || continue
    echo "ci: ${f#$dir/}"
    # Single-line "run: cmd" and multi-line "run: |" / "run: >" blocks (lines indented deeper than the key).
    awk '
      function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
      inblock { if ($0 ~ /^[ \t]*$/ || indent($0) > blockind) { if (shown < 12 && $0 !~ /^[ \t]*$/) { sub(/^[ \t]+/, ""); print "   " $0; shown++ }; next } else inblock = 0 }
      /^[ \t]*(- )?run:[ \t]*[|>][-+]?[ \t]*$/ { blockind = indent($0); inblock = 1; next }
      /^[ \t]*(- )?run:/ { if (shown < 12) { sub(/^[ \t]*(- )?run:[ \t]*/, ""); print "   " $0; shown++ } }
    ' "$f"
  done
}

tree_sig() { # $1 = repo dir; fingerprint of HEAD, index, tracked content, and untracked (non-ignored) file contents
  local dir="$1"
  git -C "$dir" rev-parse HEAD >/dev/null 2>&1 || { printf 'nogit'; return; }
  { git -C "$dir" rev-parse HEAD; git -C "$dir" status --porcelain; git -C "$dir" ls-files --stage; git -C "$dir" diff HEAD
    git -C "$dir" ls-files -o --exclude-standard | git -C "$dir" hash-object --stdin-paths; } 2>/dev/null | cksum
}
rev_of() { # $1 = repo dir; short SHA with +dirty, or (no git)
  local dir="$1" rev
  if git -C "$dir" rev-parse --short HEAD >/dev/null 2>&1; then
    rev="$(git -C "$dir" rev-parse --short HEAD)"; [ -n "$(git -C "$dir" status --porcelain 2>/dev/null)" ] && rev="$rev+dirty"; printf '%s' "$rev"
  else printf '%s' "(no git)"; fi
}

print_row() { # name cmd src dir
  local c="$1" cmd="$2" src="$3" dir="$4"
  if [ -z "$cmd" ]; then printf '%-14s %-16s %-44s %s\n' "$c" "unavailable" "-" "no tool or config found"
  elif [ "$cmd" = "-" ]; then printf '%-14s %-16s %-44s %s\n' "$c" "none (declared)" "-" "$src"
  elif first_word_exists "$cmd" "$dir"; then printf '%-14s %-16s %-44s %s\n' "$c" "configured" "$cmd" "$src"
  else printf '%-14s %-16s %-44s %s\n' "$c" "unavailable" "$cmd" "$src; $(missing_reason "$cmd" "$dir")"; fi
}

list() {
  local dir="${1:-.}"; dir="$(cd "$dir" 2>/dev/null && pwd)" || { echo "no such directory: $1" >&2; exit 2; }
  discover "$dir"; apply_overrides "$dir"
  echo "repo: $dir"
  local rev; rev="$(rev_of "$dir")"; [ "$rev" = "(no git)" ] && rev="(not a git repository)"; echo "rev:  $rev"
  [ -f "$dir/.engineering-standard.conf" ] && echo "conf: .engineering-standard.conf" || echo "conf: none (discovery only)"
  printf '%-14s %-16s %-44s %s\n' CHECK STATUS COMMAND SOURCE
  for c in $CHECKS $CUSTOM; do print_row "$c" "$(cmd_of $c)" "$(src_of $c)" "$dir"; done
  for k in coverage_threshold mutation_threshold mutation_targets; do [ -n "$(cmd_of $k)" ] && echo "$k: $(cmd_of $k)$( [ "$k" = mutation_targets ] && printf ' (recorded only; not passed to the tool)' )"; done
  unmapped "$dir"
  deps_note "$dir"
  ci_hint "$dir"
}

run() {
  local dir="." names=()
  while [ $# -gt 0 ]; do case "$1" in -C) dir="$2"; shift 2;; *) names+=("$1"); shift;; esac; done
  [ ${#names[@]} -eq 0 ] && { echo "run: name at least one check" >&2; exit 2; }
  dir="$(cd "$dir" 2>/dev/null && pwd)" || { echo "no such directory" >&2; exit 2; }
  discover "$dir"; apply_overrides "$dir"
  local worst=0
  for n in "${names[@]}"; do
    if ! valid_name "$n"; then echo "run: unknown check '$n' (valid: $CHECKS${CUSTOM:+ $CUSTOM}; declare others as check_<name>= in .engineering-standard.conf)" >&2; exit 2; fi
    local cmd="$(cmd_of $n)" at thr="" rev; at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; rev="$(rev_of "$dir")"; local before_sig; before_sig="$(tree_sig "$dir")"
    case "$n" in coverage|mutation) [ -n "$(cmd_of ${n}_threshold)" ] && thr=" threshold=$(cmd_of ${n}_threshold) threshold_enforced_by_script=no";; esac
    if [ "$cmd" = "-" ]; then
      echo "RESULT name=$n status=UNAVAILABLE exit=- rev=$rev cmd=\"\" at=$at reason=\"declared absent in .engineering-standard.conf\""; continue
    fi
    if [ -z "$cmd" ]; then
      echo "RESULT name=$n status=UNAVAILABLE exit=- rev=$rev cmd=\"\" at=$at reason=\"no command discovered or declared for '$n'\""; worst=1; continue
    fi
    local shown; shown="$(printf '%s' "$cmd" | sed 's/"/\\"/g')"
    if ! first_word_exists "$cmd" "$dir"; then
      echo "RESULT name=$n status=UNAVAILABLE exit=- rev=$rev cmd=\"$shown\" at=$at reason=\"$(missing_reason "$cmd" "$dir")\""; worst=1; continue
    fi
    case "${cmd%% *}" in npm|pnpm|yarn|bun|npx|pnpx) [ -d "$dir/node_modules" ] || echo "warning: node_modules missing in $dir; the check will probably fail for lack of dependencies" >&2;; esac
    echo "== $n: $cmd (in $dir)"
    ( cd "$dir" && CI="${CI:-1}" sh -c "$cmd" ); local code=$?
    local status=PASSED; [ $code -ne 0 ] && { status=FAILED; worst=1; }
    local after; after="$(rev_of "$dir")"; local changed=""; [ "$(tree_sig "$dir")" != "$before_sig" ] && changed=" tree_changed_by_check=yes"
    local reason=""; [ $code -eq 127 ] && reason=' reason="exit 127: usually a command inside the check was not found; confirm from the output above"'
    echo "RESULT name=$n status=$status exit=$code rev=$after cmd=\"$shown\" at=$at$thr$changed$reason"
  done
  return $worst
}

case "${1:-}" in
  list) shift; list "$@" ;;
  run) shift; run "$@" ;;
  -h|--help|help|"") usage ;;
  *) echo "unknown subcommand: $1" >&2; usage >&2; exit 2 ;;
esac
