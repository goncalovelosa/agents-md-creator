#!/bin/bash
# Tests for validate-agents-md.sh and audit-agents-md.sh.
# Usage: bash tests/test-validate-agents-md.sh

set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VALIDATE="$ROOT/scripts/validate-agents-md.sh"
AUDIT="$ROOT/scripts/audit-agents-md.sh"
TMP=$(mktemp -d)
FAILURES=0
PASSED=0

cleanup() {
    rm -rf "$TMP"
}
trap cleanup EXIT

fail() {
    FAILURES=$((FAILURES + 1))
    printf 'FAIL %s\n' "$1" >&2
    if [ -n "${2:-}" ]; then
        printf '%s\n' "$2" >&2
    fi
}

ok() {
    PASSED=$((PASSED + 1))
    printf 'PASS %s\n' "$1"
}

run_cmd() {
    set +e
    CMD_OUT=$("$@" 2>&1)
    CMD_CODE=$?
    set -e
}

assert_clean() {
    local name=$1
    shift
    run_cmd "$@"
    if [ "$CMD_CODE" -ne 0 ] || printf '%s' "$CMD_OUT" | grep -q "WITH WARNINGS" || printf '%s' "$CMD_OUT" | grep -q "VALIDATION FAILED"; then
        fail "$name" "$CMD_OUT"
    elif ! printf '%s' "$CMD_OUT" | grep -q "VALIDATION PASSED"; then
        fail "$name" "$CMD_OUT"
    else
        ok "$name"
    fi
}

assert_warn() {
    local name=$1
    local needle=$2
    shift 2
    run_cmd "$@"
    if [ "$CMD_CODE" -ne 0 ] || ! printf '%s' "$CMD_OUT" | grep -q "WITH WARNINGS" || ! printf '%s' "$CMD_OUT" | grep -F -q "$needle"; then
        fail "$name (expected warning: $needle, exit 0)" "$CMD_OUT"
    else
        ok "$name"
    fi
}

assert_fail() {
    local name=$1
    local needle=$2
    shift 2
    run_cmd "$@"
    if [ "$CMD_CODE" -ne 1 ] || ! printf '%s' "$CMD_OUT" | grep -q "VALIDATION FAILED" || ! printf '%s' "$CMD_OUT" | grep -F -q "$needle"; then
        fail "$name (expected error: $needle, exit 1)" "$CMD_OUT"
    else
        ok "$name"
    fi
}

assert_exit() {
    local name=$1
    local needle=$2
    shift 2
    run_cmd "$@"
    if [ "$CMD_CODE" -ne 1 ] || ! printf '%s' "$CMD_OUT" | grep -F -q "$needle"; then
        fail "$name (expected exit 1: $needle)" "$CMD_OUT"
    else
        ok "$name"
    fi
}

assert_usage() {
    local name=$1
    shift
    run_cmd "$@"
    if [ "$CMD_CODE" -ne 2 ]; then
        fail "$name (expected exit 2)" "$CMD_OUT"
    else
        ok "$name"
    fi
}

write_base() {
    local file=$1
    cat <<'EOF' > "$file"
# Demo

## Dev Setup
Install dependencies with the project package manager.

## Build
Run the project build before release.

## Code Style
Use the repository formatter.

## Testing
Run the test suite before committing.
EOF
}

set_lines() {
    local file=$1
    local target=$2
    local n
    n=$(wc -l < "$file" | tr -d ' ')
    if [ "$n" -gt "$target" ]; then
        echo "base has $n lines, wanted $target" >&2
        return 1
    fi
    while [ "$(wc -l < "$file" | tr -d ' ')" -lt "$target" ]; do
        printf '\n' >> "$file"
    done
}

# --- shipped templates and examples ---
for file in "$ROOT"/templates/*.md; do
    assert_clean "validate $(basename "$file")" "$VALIDATE" "$file"
done
for file in "$ROOT"/references/examples/*.md; do
    run_cmd "$VALIDATE" "$file"
    if [ "$CMD_CODE" -ne 0 ]; then
        fail "example $(basename "$file") errored" "$CMD_OUT"
    else
        ok "example $(basename "$file") does not error"
    fi
done
for file in "$ROOT"/templates/*.md; do
    assert_clean "audit $(basename "$file")" "$AUDIT" "$file"
done

# --- line boundaries ---
write_base "$TMP/min60.md"
set_lines "$TMP/min60.md" 60
assert_clean "minimal 60 lines" "$VALIDATE" --profile minimal "$TMP/min60.md"

write_base "$TMP/min61.md"
set_lines "$TMP/min61.md" 61
assert_warn "minimal 61 lines" "Above the clean line range" "$VALIDATE" --profile minimal "$TMP/min61.md"

write_base "$TMP/std150.md"
set_lines "$TMP/std150.md" 150
assert_clean "default 150 lines" "$VALIDATE" "$TMP/std150.md"

write_base "$TMP/std151.md"
set_lines "$TMP/std151.md" 151
assert_warn "default 151 lines" "Above the clean line range" "$VALIDATE" "$TMP/std151.md"

write_base "$TMP/std299.md"
set_lines "$TMP/std299.md" 299
assert_warn "default 299 lines" "Above the clean line range" "$VALIDATE" "$TMP/std299.md"

write_base "$TMP/std300.md"
set_lines "$TMP/std300.md" 300
assert_fail "default 300 lines" "Over the line ceiling" "$VALIDATE" "$TMP/std300.md"

write_base "$TMP/short.md"
assert_clean "short file is not padded" "$VALIDATE" --profile minimal "$TMP/short.md"
if printf '%s' "$CMD_OUT" | grep -q "Too short"; then
    fail "short file warned about word count"
else
    ok "short file has no word-count warning"
fi

write_base "$TMP/override.md"
set_lines "$TMP/override.md" 80
assert_warn "profile minimal at 80 lines" "Above the clean line range" "$VALIDATE" --profile minimal "$TMP/override.md"
assert_clean "default allows 80 lines" "$VALIDATE" "$TMP/override.md"

# --- structure and syntax ---
cat > "$TMP/atpath.md" <<'EOF'
# Demo

## Dev Setup
Install with npm.

## Build
Build the app.

## Code Style
See @docs/style.md for the style.

## Testing
Run the suite.
EOF
assert_warn "@file.md import warns" "Tool file import" "$VALIDATE" "$TMP/atpath.md"

cat > "$TMP/css.md" <<'EOF'
# Demo

## Dev Setup
Install with npm.

## Build
Build the app.

## Code Style
Do not use @path in this file.
The import form is `@AGENTS.md` and styles use @import and @include.

## Testing
Run the suite.
EOF
assert_clean "css at-rules and negated @path are ignored" "$VALIDATE" "$TMP/css.md"

cat > "$TMP/email.md" <<'EOF'
# Demo

## Dev Setup
Contact dev@example.com before install.

## Build
Run the build.

## Code Style
Use the formatter.

## Testing
Run the suite.
EOF
assert_clean "email is not tool syntax" "$VALIDATE" "$TMP/email.md"

cat > "$TMP/nosection.md" <<'EOF'
# Demo
Just a paragraph and nothing else worth validating here today.
EOF
assert_warn "missing sections" "Missing: Dev Setup" "$VALIDATE" "$TMP/nosection.md"

# A section needs a real heading: whole words only, and not a comment in a code block.
cat > "$TMP/lookalike.md" <<'EOF'
# Demo

## Latest rebuilds
Notes about the newest release.

```bash
## Dev Setup, Build, Test, Code Style
make all
```
EOF
run_cmd "$VALIDATE" "$TMP/lookalike.md"
for section in "Dev Setup" "Build" "Test" "Code Style"; do
    case "$CMD_OUT" in
        *"Missing: $section"*) ok "lookalike heading does not count as $section" ;;
        *) fail "lookalike heading counted as $section" "$CMD_OUT" ;;
    esac
done

write_base "$TMP/underscore.md"
printf '\nPrefix unused arguments with an underscore.\n' >> "$TMP/underscore.md"
assert_clean "underscore is ordinary technical vocabulary" "$VALIDATE" "$TMP/underscore.md"

write_base "$TMP/filler.md"
printf '\nIt is crucial to delve into the logs.\n' >> "$TMP/filler.md"
assert_warn "filler vocabulary warns" "crucial" "$VALIDATE" "$TMP/filler.md"

assert_exit "missing file" "File not found" "$VALIDATE" "$TMP/no-such-file.md"
ln -s "$TMP/no-such-file.md" "$TMP/broken-agents.md"
assert_exit "broken AGENTS.md symlink" "Broken symlink" "$VALIDATE" "$TMP/broken-agents.md"

assert_usage "unknown profile" "$VALIDATE" --profile huge "$TMP/email.md"
assert_usage "unknown flag" "$VALIDATE" --nope "$TMP/email.md"
run_cmd "$VALIDATE" --help
if [ "$CMD_CODE" -ne 0 ]; then
    fail "--help exit"
else
    ok "--help exit"
fi

# instruction budget: many bullets, still under 300 lines
write_base "$TMP/bullets.md"
i=0
while [ "$i" -lt 151 ]; do
    printf -- '- Step %s stays specific.\n' "$i" >> "$TMP/bullets.md"
    i=$((i + 1))
done
assert_warn "instruction budget" "Instruction budget" "$VALIDATE" "$TMP/bullets.md"

# --- entrypoints ---
mkdir -p "$TMP/proj"
write_base "$TMP/proj/AGENTS.md"
ln -s AGENTS.md "$TMP/proj/CLAUDE.md"
assert_clean "CLAUDE.md symlink" "$VALIDATE" "$TMP/proj/AGENTS.md"
if ! printf '%s' "$CMD_OUT" | grep -q "CLAUDE.md"; then
    fail "symlink success did not mention CLAUDE.md" "$CMD_OUT"
else
    ok "symlink success mentions CLAUDE.md"
fi

rm "$TMP/proj/CLAUDE.md"
printf 'Follow a different set of rules.\n' > "$TMP/proj/CLAUDE.md"
assert_warn "CLAUDE.md copy" "Entrypoint does not point at" "$VALIDATE" "$TMP/proj/AGENTS.md"
if ! printf '%s' "$CMD_OUT" | grep -q "ln -sfn"; then
    fail "copy warning missing ln command" "$CMD_OUT"
else
    ok "copy warning includes ln -sfn"
fi

rm "$TMP/proj/CLAUDE.md"
printf 'other\n' > "$TMP/proj/OTHER.md"
ln -s OTHER.md "$TMP/proj/AGENT.md"
assert_warn "AGENT.md points elsewhere" "Symlink points elsewhere:" "$VALIDATE" "$TMP/proj/AGENTS.md"

rm "$TMP/proj/AGENT.md"
ln -s missing-target.md "$TMP/proj/GEMINI.md"
assert_warn "GEMINI.md broken symlink" "Broken symlink:" "$VALIDATE" "$TMP/proj/AGENTS.md"

printf '@AGENTS.md\n\nClaude-specific: ask before a deploy.\n' > "$TMP/proj/CLAUDE.md"
rm -f "$TMP/proj/AGENT.md" "$TMP/proj/GEMINI.md"
assert_clean "CLAUDE.md import bridge" "$VALIDATE" "$TMP/proj/AGENTS.md"

mkdir -p "$TMP/copied"
cat > "$TMP/copied/AGENTS.md" <<'EOF'
# AGENTS.md — project rules

Install dependencies with the project package manager before you start.

Run the project build before release and fix the failures.

Use the repository formatter and do not invent a second style.

Run the test suite before committing any change to this repo.

Keep notes in the references directory instead of this file.

## Dev Setup
Install.

## Build
Build.

## Code Style
Style.

## Testing
Test.
EOF
cp "$TMP/copied/AGENTS.md" "$TMP/copied/CLAUDE.md"
assert_warn "verbatim CLAUDE.md copy" "Entrypoint repeats" "$VALIDATE" "$TMP/copied/AGENTS.md"

# validating AGENT.md itself must not warn that it is not a symlink to itself
mkdir -p "$TMP/solo"
write_base "$TMP/solo/AGENT.md"
rm -f "$TMP/solo/CLAUDE.md" "$TMP/solo/GEMINI.md" "$TMP/solo/AGENTS.md"
assert_clean "validating AGENT.md does not flag itself" "$VALIDATE" "$TMP/solo/AGENT.md"

# --- audit paths and scripts, from another working directory ---
mkdir -p "$TMP/repo/docs" "$TMP/repo/src"
printf 'guide\n' > "$TMP/repo/docs/guide.md"
printf 'export const a = 1\n' > "$TMP/repo/src/a.ts"
cat > "$TMP/repo/package.json" <<'EOF'
{
  "scripts": {
    "build": "echo build",
    "test": "echo test"
  }
}
EOF
cat > "$TMP/repo/AGENTS.md" <<'EOF'
# Demo

## Dev Setup
- Install: `pnpm install`

## Build
- Build: `pnpm build`

## Code Style
See [the guide](docs/guide.md) and `src/missing.md`.
Skip `packages/[name]/AGENTS.md`, https://example.com/docs, and `~/.taskmaster.db`.
Also see `@sentry/react`, `src/**/*.test.ts`, and `@/components/Button`.
Use pnpm workspace and pnpm override when talking about the repo.
Run `pnpm tsc`, `pnpm vitest`, and `pnpm eslint` on one file.
See `src/a.ts:12`, `origin/dev`, `next/image`, `.md`, and `feat/short-description`.

## Testing
- Test: `pnpm test`
- Missing: `pnpm run missing-script`
- Filtered: `pnpm --filter web test`
EOF
pushd /tmp >/dev/null
assert_warn "stale path from other cwd" "Missing path:" "$AUDIT" "$TMP/repo/AGENTS.md"
popd >/dev/null
if printf '%s' "$CMD_OUT" | grep -F -q "docs/guide.md"; then
    fail "existing path was flagged" "$CMD_OUT"
else
    ok "existing path was not flagged"
fi
if printf '%s' "$CMD_OUT" | grep -F -q "packages/"; then
    fail "placeholder path was flagged" "$CMD_OUT"
else
    ok "placeholder path was not flagged"
fi
if printf '%s' "$CMD_OUT" | grep -F -q "example.com"; then
    fail "URL was flagged" "$CMD_OUT"
else
    ok "URL was not flagged"
fi
if ! printf '%s' "$CMD_OUT" | grep -F -q "Script not in package.json:"; then
    fail "missing script was not flagged" "$CMD_OUT"
else
    ok "missing script was flagged"
fi
if printf '%s' "$CMD_OUT" | grep -F -q "package.json: install" || printf '%s' "$CMD_OUT" | grep -F -q "Script not in package.json: install"; then
    fail "pnpm install was treated as a script" "$CMD_OUT"
else
    ok "pnpm install was not treated as a script"
fi
if printf '%s' "$CMD_OUT" | grep -F -q "Script not in package.json: build" || printf '%s' "$CMD_OUT" | grep -F -q "Script not in package.json: test"; then
    fail "real scripts were flagged" "$CMD_OUT"
else
    ok "real scripts were not flagged"
fi
for false_hit in '@sentry/react' 'src/**/*.test.ts' '@/components/Button' 'workspace' 'override' 'tsc' 'vitest' 'eslint' 'origin/dev' 'next/image' 'feat/short-description' 'src/a.ts'; do
    if printf '%s' "$CMD_OUT" | grep -F -q "$false_hit"; then
        fail "false audit hit: $false_hit" "$CMD_OUT"
    else
        ok "no false audit hit: $false_hit"
    fi
done

# duplicate heading, contradiction, bloated section
cat > "$TMP/repo/drift.md" <<'EOF'
# Demo

## Dev Setup
Install the dependencies.

## Build
Run the build.

## Build
Run the build again.

## Code Style
- Use semicolons
- Don't use semicolons

## Testing
Run the suite.
EOF
assert_warn "duplicate heading" "Duplicate heading:" "$AUDIT" "$TMP/repo/drift.md"
assert_warn "contradiction" "Possible contradiction:" "$AUDIT" "$TMP/repo/drift.md"

write_base "$TMP/repo/bloat.md" standard
printf '\n## Notes\n' >> "$TMP/repo/bloat.md"
i=0
while [ "$i" -lt 61 ]; do
    printf 'Line %s of a section that should be a linked doc.\n' "$i" >> "$TMP/repo/bloat.md"
    i=$((i + 1))
done
assert_warn "bloated section" "Bloated section:" "$AUDIT" "$TMP/repo/bloat.md"
if printf '%s' "$CMD_OUT" | grep -q "Above the clean line range"; then
    fail "61-line section pushed the file over 150 lines" "$CMD_OUT"
else
    ok "bloated section stayed inside the file line budget"
fi

# jq missing: PATH without jq, but with the tools the script needs
NOJQ=$(mktemp -d "$TMP/nojq.XXXX")
for tool in grep sed awk wc sort uniq mktemp basename dirname readlink tr rm; do
    src=$(command -v "$tool" || true)
    if [ -n "$src" ]; then
        ln -s "$src" "$NOJQ/$tool"
    fi
done
write_base "$TMP/repo/needs-jq.md"
printf '\nUse `pnpm run test` after a change.\n' >> "$TMP/repo/needs-jq.md"
FILTERED=""
IFS=':'
for dir in $PATH; do
    if [ -x "$dir/jq" ]; then
        continue
    fi
    if [ -z "$FILTERED" ]; then
        FILTERED=$dir
    else
        FILTERED="$FILTERED:$dir"
    fi
done
unset IFS
# Put copies of required tools first, and do not include jq.
run_cmd env PATH="$NOJQ:$FILTERED" "$VALIDATE" --audit "$TMP/repo/needs-jq.md"
if [ "$CMD_CODE" -ne 0 ] || ! printf '%s' "$CMD_OUT" | grep -q "jq is not installed"; then
    fail "missing jq should warn and exit 0" "$CMD_OUT"
else
    ok "missing jq warns and exits 0"
fi

mkdir -p "$TMP/bins/node_modules/.bin"
printf '{ "scripts": { "build": "echo build" } }\n' > "$TMP/bins/package.json"
cat > "$TMP/bins/AGENTS.md" <<'EOF'
# Demo

## Dev Setup
Install.

## Build
`pnpm build`

## Code Style
Style.

## Testing
`pnpm supabase` and `pnpm graphql-codegen`
EOF
assert_warn "missing local binary" "Not installed beside the file:" "$AUDIT" "$TMP/bins/AGENTS.md"
if printf '%s' "$CMD_OUT" | grep -F -q "Not installed beside the file: build"; then
    fail "package.json script was treated as a missing binary" "$CMD_OUT"
else
    ok "package.json script was not treated as a missing binary"
fi

# A tool writes the lines between BEGIN: and END: comments, and their paths can be relative to that tool's package.
mkdir -p "$TMP/managed/docs"
managed_head='# Demo\n\n## Dev Setup\nInstall.\n\n## Build\nBuild.\n\n## Code Style\nStyle.\n\n## Testing\nTest.\n\n'
printf "$managed_head"'<!-- BEGIN:tool-rules -->\nRead `docs/tool.md`.\n<!-- END:tool-rules -->\n' > "$TMP/managed/AGENTS.md"
run_cmd "$AUDIT" "$TMP/managed/AGENTS.md"
if printf '%s' "$CMD_OUT" | grep -q "Missing path"; then
    fail "a path inside a managed block is not reported" "$CMD_OUT"
else
    ok "a path inside a managed block is not reported"
fi
printf "$managed_head"'<!-- BEGIN:tool-rules -->\nText.\n<!-- END:tool-rules -->\nRead `docs/ours.md`.\n' > "$TMP/managed/AGENTS.md"
assert_warn "a path after a managed block" "docs/ours.md" "$AUDIT" "$TMP/managed/AGENTS.md"
printf "$managed_head"'<!-- BEGIN:tool-rules -->\nRead `docs/open.md`.\n' > "$TMP/managed/AGENTS.md"
assert_warn "a path in a block that never ends" "docs/open.md" "$AUDIT" "$TMP/managed/AGENTS.md"

# creation helpers still run
SMOKE=$(mktemp -d "$TMP/smoke.XXXX")
run_cmd "$ROOT/scripts/gather-context.sh" "$SMOKE"
if [ "$CMD_CODE" -ne 0 ]; then
    fail "gather-context.sh" "$CMD_OUT"
else
    ok "gather-context.sh"
fi
mkdir -p "$SMOKE/mono/apps/web" "$SMOKE/mono/packages/db"
printf 'packages:\n  - "apps/*"\n' > "$SMOKE/mono/pnpm-workspace.yaml"
printf '{ "scripts": { "lint": "oxlint" } }\n' > "$SMOKE/mono/package.json"
printf '{ "name": "@demo/web" }\n' > "$SMOKE/mono/apps/web/package.json"
printf '{ "name": "@demo/db" }\n' > "$SMOKE/mono/packages/db/package.json"
run_cmd "$ROOT/scripts/gather-context.sh" "$SMOKE/mono"
for want in "@demo/web (apps/web)" "@demo/db (packages/db)" "lint: oxlint"; do
    if [ "$CMD_CODE" -ne 0 ] || ! printf '%s' "$CMD_OUT" | grep -F -q -- "$want"; then
        fail "gather-context.sh lists '$want' in a monorepo" "$CMD_OUT"
    else
        ok "gather-context.sh lists '$want' in a monorepo"
    fi
done
run_cmd "$ROOT/scripts/gather-context.sh" "$SMOKE/nowhere"
if [ "$CMD_CODE" -ne 1 ] || printf '%s' "$CMD_OUT" | grep -q "command not found"; then
    fail "gather-context.sh on a missing directory" "$CMD_OUT"
else
    ok "gather-context.sh on a missing directory"
fi
run_cmd "$ROOT/scripts/interview.sh" --non-interactive --project "$SMOKE" --output "$SMOKE/ctx.json"
if [ "$CMD_CODE" -ne 0 ] || [ ! -f "$SMOKE/ctx.json" ]; then
    fail "interview.sh --non-interactive" "$CMD_OUT"
else
    ok "interview.sh --non-interactive"
fi

echo ""
echo "Passed: $PASSED"
echo "Failed: $FAILURES"
if [ "$FAILURES" -ne 0 ]; then
    exit 1
fi
