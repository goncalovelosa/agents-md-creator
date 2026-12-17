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
    local profile=${2:-}
    {
        if [ -n "$profile" ]; then
            printf '<!-- agents-md-profile: %s -->\n' "$profile"
        fi
        cat <<'EOF'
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
    } > "$file"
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

# --- docs match the validator help text ---
HELP=$("$VALIDATE" --help)
for line in \
    'minimal: <=60 lines (warn above 60, error at 300)' \
    'standard: <=150 lines (warn above 150, error at 300)' \
    'monorepo-root: <=150 lines (warn above 150, error at 300)' \
    'monorepo-package: <=150 lines (warn above 150, error at 300)' \
    'auto: <=150 lines (warn above 150, error at 300)'
do
    if ! printf '%s\n' "$HELP" | grep -F -q "$line"; then
        fail "help contains: $line"
    else
        ok "help contains: $line"
    fi
    for doc in "$ROOT/SKILL.md" "$ROOT/README.md" "$ROOT/references/best-practices.md"; do
        if ! grep -F -q "$line" "$doc"; then
            fail "$(basename "$doc") contains: $line"
        else
            ok "$(basename "$doc") contains: $line"
        fi
    done
done

if grep -R -n --include='*.md' --include='*.sh' '335-535' "$ROOT" | grep -v '/tests/'; then
    fail "335-535 still appears in the repo"
else
    ok "335-535 is gone"
fi

if grep -R -n --include='*.md' --include='*.sh' '800 words' "$ROOT" | grep -v '/tests/'; then
    fail "800 words still appears in the repo"
else
    ok "800-word cap is gone"
fi

for spec in \
    "references/examples/node-api.md|174 words, 55 lines" \
    "references/examples/react-frontend.md|159 words, 52 lines" \
    "references/examples/go-cli.md|143 words, 52 lines"
do
    file=${spec%%|*}
    label=${spec#*|}
    words=$(wc -w < "$ROOT/$file" | tr -d ' ')
    lines=$(wc -l < "$ROOT/$file" | tr -d ' ')
    actual="$words words, $lines lines"
    if [ "$actual" != "$label" ]; then
        fail "measured $file is $actual, docs say $label"
    elif ! grep -F -q "$label" "$ROOT/SKILL.md" || ! grep -F -q "$label" "$ROOT/README.md"; then
        fail "docs missing measured label $label"
    else
        ok "measured counts match docs for $(basename "$file")"
    fi
done

# --- shipped templates and examples ---
for file in "$ROOT"/templates/*.md "$ROOT"/references/examples/*.md; do
    assert_clean "validate $(basename "$file")" "$VALIDATE" "$file"
done
for file in "$ROOT"/templates/*.md; do
    assert_clean "audit $(basename "$file")" "$AUDIT" "$file"
done

# --- line boundaries ---
write_base "$TMP/min60.md" minimal
set_lines "$TMP/min60.md" 60
assert_clean "minimal 60 lines" "$VALIDATE" "$TMP/min60.md"

write_base "$TMP/min61.md" minimal
set_lines "$TMP/min61.md" 61
assert_warn "minimal 61 lines" "Above the clean line range" "$VALIDATE" "$TMP/min61.md"

write_base "$TMP/std150.md" standard
set_lines "$TMP/std150.md" 150
assert_clean "standard 150 lines" "$VALIDATE" "$TMP/std150.md"

write_base "$TMP/std151.md" standard
set_lines "$TMP/std151.md" 151
assert_warn "standard 151 lines" "Above the clean line range" "$VALIDATE" "$TMP/std151.md"

write_base "$TMP/std299.md" standard
set_lines "$TMP/std299.md" 299
assert_warn "standard 299 lines" "Above the clean line range" "$VALIDATE" "$TMP/std299.md"

write_base "$TMP/std300.md" standard
set_lines "$TMP/std300.md" 300
assert_fail "standard 300 lines" "Over the line ceiling" "$VALIDATE" "$TMP/std300.md"

write_base "$TMP/short.md" minimal
assert_clean "short minimal file is not padded" "$VALIDATE" "$TMP/short.md"
if printf '%s' "$CMD_OUT" | grep -q "Too short"; then
    fail "short file warned about word count"
else
    ok "short file has no word-count warning"
fi

write_base "$TMP/auto151.md"
set_lines "$TMP/auto151.md" 151
assert_warn "auto 151 lines" "Above the clean line range" "$VALIDATE" "$TMP/auto151.md"

write_base "$TMP/override.md" minimal
set_lines "$TMP/override.md" 80
assert_warn "marker minimal at 80 lines" "Above the clean line range" "$VALIDATE" "$TMP/override.md"
assert_clean "flag overrides marker" "$VALIDATE" --profile standard "$TMP/override.md"

# --- structure and syntax ---
cat > "$TMP/atpath.md" <<'EOF'
<!-- agents-md-profile: standard -->
# Demo

## Dev Setup
Install with npm.

## Build
Build the app.

## Code Style
See @path/src for the style.

## Testing
Run the suite.
EOF
assert_fail "@path is an error" "Tool-specific syntax" "$VALIDATE" "$TMP/atpath.md"

cat > "$TMP/email.md" <<'EOF'
<!-- agents-md-profile: minimal -->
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
assert_fail "missing sections" "Missing: Dev Setup" "$VALIDATE" "$TMP/nosection.md"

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
write_base "$TMP/bullets.md" standard
i=0
while [ "$i" -lt 151 ]; do
    printf -- '- Step %s stays specific.\n' "$i" >> "$TMP/bullets.md"
    i=$((i + 1))
done
assert_warn "instruction budget" "Instruction budget" "$VALIDATE" "$TMP/bullets.md"

# --- entrypoints ---
mkdir -p "$TMP/proj"
write_base "$TMP/proj/AGENTS.md" minimal
ln -s AGENTS.md "$TMP/proj/CLAUDE.md"
assert_clean "CLAUDE.md symlink" "$VALIDATE" "$TMP/proj/AGENTS.md"
if ! printf '%s' "$CMD_OUT" | grep -q "CLAUDE.md"; then
    fail "symlink success did not mention CLAUDE.md" "$CMD_OUT"
else
    ok "symlink success mentions CLAUDE.md"
fi

rm "$TMP/proj/CLAUDE.md"
printf 'Follow a different set of rules.\n' > "$TMP/proj/CLAUDE.md"
assert_warn "CLAUDE.md copy" "Regular file (not a symlink):" "$VALIDATE" "$TMP/proj/AGENTS.md"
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

# validating AGENT.md itself must not warn that it is not a symlink to itself
write_base "$TMP/proj/AGENT-ONLY.md" minimal
cp "$TMP/proj/AGENT-ONLY.md" "$TMP/solo/AGENT.md" 2>/dev/null || mkdir -p "$TMP/solo"
cp "$TMP/proj/AGENT-ONLY.md" "$TMP/solo/AGENT.md"
rm -f "$TMP/solo/CLAUDE.md" "$TMP/solo/GEMINI.md" "$TMP/solo/AGENTS.md"
assert_clean "validating AGENT.md does not flag itself" "$VALIDATE" "$TMP/solo/AGENT.md"

# --- audit paths and scripts, from another working directory ---
mkdir -p "$TMP/repo/docs" "$TMP/repo/src"
printf 'guide\n' > "$TMP/repo/docs/guide.md"
cat > "$TMP/repo/package.json" <<'EOF'
{
  "scripts": {
    "build": "echo build",
    "test": "echo test"
  }
}
EOF
cat > "$TMP/repo/AGENTS.md" <<'EOF'
<!-- agents-md-profile: standard -->
# Demo

## Dev Setup
- Install: `pnpm install`

## Build
- Build: `pnpm build`

## Code Style
See [the guide](docs/guide.md) and `src/missing.md`.
Skip `packages/[name]/AGENTS.md`, https://example.com/docs, and `~/.taskmaster.db`.

## Testing
- Test: `pnpm test`
- Missing: `pnpm missing-script`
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

# duplicate heading, contradiction, bloated section
cat > "$TMP/repo/drift.md" <<'EOF'
<!-- agents-md-profile: standard -->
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
write_base "$TMP/repo/needs-jq.md" standard
printf '\nUse `pnpm test` after a change.\n' >> "$TMP/repo/needs-jq.md"
cp "$TMP/repo/package.json" "$TMP/repo/package.json.bak"
# package.json is beside needs-jq.md
run_cmd env PATH="$NOJQ:/usr/bin:/bin" "$VALIDATE" --audit "$TMP/repo/needs-jq.md"
# If /usr/bin still contains jq this does not hide it. Build a PATH that drops jq's directory.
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

# creation helpers still run
SMOKE=$(mktemp -d "$TMP/smoke.XXXX")
run_cmd "$ROOT/scripts/gather-context.sh" "$SMOKE"
if [ "$CMD_CODE" -ne 0 ]; then
    fail "gather-context.sh" "$CMD_OUT"
else
    ok "gather-context.sh"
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
