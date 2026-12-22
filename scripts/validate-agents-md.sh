#!/bin/bash
# Validate AGENTS.md structure, length, and (optionally) drift.
# Usage: validate-agents-md.sh [--profile NAME] [--audit] [path/to/AGENTS.md]
#
# Length is wc -l on the whole file (headings and code fences included).
# The cited sources limit lines and instruction count, not a word band.
# Do not add lines or words to reach a target.
#
# Sources:
#   HumanLayer: under 300 lines is the consensus; their root file is under 60.
#   Frontier models follow ~150-200 instructions; a harness prompt already uses ~50.
#   agents.md: no required headings; nested files; symlink AGENT.md -> AGENTS.md.
#   Builder.io: keep the file small; point CLAUDE.md at AGENTS.md with a short file.
#
# Line budgets (stated once; --help prints the same lines):
#   default: <=150 lines (warn above 150, error at 300)
#   minimal: <=60 lines (warn above 60, error at 300)
#
# Pass --profile minimal for a small repo. Any other invocation uses default.
#
# --audit adds non-destructive checks (paths, package.json scripts,
# duplicate headings/bullets, contradictory bullets, oversized sections).
# Nothing in this script writes, deletes, or executes project commands.
#
# Exit codes: 0 pass or pass with warnings, 1 errors, 2 usage error.

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

PROFILE_ARG=""
AUDIT=0
AGENTS_FILE=""
FILE_SET=0
ERRORS=0
WARNINGS=0
SECTION_LINE_BUDGET=60
INSTRUCTION_BUDGET=150
LINE_CEILING=300

usage() {
    cat <<'EOF'
Usage: validate-agents-md.sh [--profile NAME] [--audit] [path/to/AGENTS.md]

Check AGENTS.md structure and length. Default path is ./AGENTS.md.
Warnings exit 0. Errors exit 1. Usage mistakes exit 2.

Line limits come from the cited sources, not from a word target.
HumanLayer: under 300 lines is best, and shorter is better (their root
file is under 60). Do not pad. Word count is printed and not scored.

  default: <=150 lines (warn above 150, error at 300)
  minimal: <=60 lines (warn above 60, error at 300)

--profile minimal selects the 60-line budget. The default is 150.
agents.md requires no headings. Missing Dev Setup, Build, Test, or Code
Style sections are warnings. HumanLayer says not to spend the file on
style rules a linter can enforce.

--audit (also scripts/audit-agents-md.sh) adds warnings for:
  markdown link targets that do not exist, and backtick paths that contain
  a slash, whose first segment exists beside the file, and whose target does not
  npm/pnpm/yarn/bun run <name> missing from package.json scripts; a bare
  <pm> <name> only when node_modules/.bin exists and lacks that name
  duplicate headings, duplicate bullets, and negated contradictions
  a section over 60 lines (HumanLayer's whole root file is shorter)

Entrypoint check always runs. CLAUDE.md, AGENT.md, and GEMINI.md may be a
symlink to this file, or a pointer/import file that names it (Claude Code:
@AGENTS.md, plus any tool-specific lines; Builder.io: a line that says to
follow ./AGENTS.md). The script never creates or removes them.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --help|-h)
            usage
            exit 0
            ;;
        --audit)
            AUDIT=1
            shift
            ;;
        --profile)
            if [ $# -lt 2 ]; then
                echo "Missing value for --profile"
                echo "Run with --help for usage."
                exit 2
            fi
            PROFILE_ARG="$2"
            shift 2
            ;;
        --profile=*)
            PROFILE_ARG="${1#--profile=}"
            if [ -z "$PROFILE_ARG" ]; then
                echo "Missing value for --profile"
                echo "Run with --help for usage."
                exit 2
            fi
            shift
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "Unknown option: $1"
            echo "Run with --help for usage."
            exit 2
            ;;
        *)
            if [ "$FILE_SET" -eq 1 ]; then
                echo "Unexpected extra argument: $1"
                echo "Run with --help for usage."
                exit 2
            fi
            AGENTS_FILE="$1"
            FILE_SET=1
            shift
            ;;
    esac
done

if [ "$FILE_SET" -eq 0 ] && [ $# -gt 0 ]; then
    AGENTS_FILE="$1"
    FILE_SET=1
    shift
    if [ $# -gt 0 ]; then
        echo "Unexpected extra argument: $1"
        echo "Run with --help for usage."
        exit 2
    fi
fi

if [ "$FILE_SET" -eq 0 ]; then
    AGENTS_FILE="AGENTS.md"
fi

if [ -L "$AGENTS_FILE" ] && [ ! -e "$AGENTS_FILE" ]; then
    echo -e "${RED}❌ Error: Broken symlink${NC}"
    echo "   File: $AGENTS_FILE"
    echo "   Solution: Point the symlink at a real AGENTS.md or replace it with a file."
    exit 1
fi

if [ ! -f "$AGENTS_FILE" ]; then
    echo -e "${RED}❌ Error: File not found${NC}"
    echo "   File: $AGENTS_FILE"
    echo "   Solution: Create AGENTS.md first using a template:"
    echo "     cp templates/standard.md AGENTS.md"
    exit 1
fi

load_profile() {
    case "$1" in
        minimal)
            GOOD_LINES=60
            ;;
        default)
            GOOD_LINES=150
            ;;
        *)
            echo "Unknown profile: $1"
            echo "Expected: minimal, or omit --profile for the default."
            exit 2
            ;;
    esac
}

range_text() {
    case "$1" in
        minimal) printf '%s\n' 'minimal: <=60 lines (warn above 60, error at 300)' ;;
        default) printf '%s\n' 'default: <=150 lines (warn above 150, error at 300)' ;;
        *) printf '%s\n' "$1" ;;
    esac
}

if [ -n "$PROFILE_ARG" ]; then
    PROFILE=$(printf '%s' "$PROFILE_ARG" | tr '[:upper:]' '[:lower:]')
    PROFILE_SOURCE="flag"
else
    PROFILE="default"
    PROFILE_SOURCE="default"
fi

load_profile "$PROFILE"
RANGE_LABEL=$(range_text "$PROFILE")

add_warning() {
    WARNINGS=$((WARNINGS + 1))
}

add_error() {
    ERRORS=$((ERRORS + 1))
}

WORDS=$(wc -w < "$AGENTS_FILE" | tr -d ' ')
LINES=$(wc -l < "$AGENTS_FILE" | tr -d ' ')
FILE_DIR=$(cd "$(dirname "$AGENTS_FILE")" && pwd)
FILE_BASE=$(basename "$AGENTS_FILE")

echo "Validating $AGENTS_FILE..."
echo "Profile: $PROFILE ($PROFILE_SOURCE)"
echo ""

echo "📏 Length Check:"
echo "   Lines are the limit the sources use. Words are shown and not scored."
echo "   HumanLayer: under 300 lines is best, shorter is better. Do not pad."
echo "   $RANGE_LABEL"
echo "   Also $WORDS words (wc -w). There is no word target."

if [ "$LINES" -ge "$LINE_CEILING" ]; then
    echo -e "   ${RED}❌ ERROR: Over the line ceiling${NC}"
    echo "      Current: $LINES lines, $WORDS words"
    echo "      $RANGE_LABEL"
    echo "      Why: HumanLayer's consensus is that under 300 lines is best for AGENTS.md / CLAUDE.md."
    echo "      Fix: Move task-specific guides to references/ and leave a short rule plus a link."
    add_error
elif [ "$LINES" -gt "$GOOD_LINES" ]; then
    echo -e "   ${YELLOW}⚠️  Above the clean line range${NC}"
    echo "      Current: $LINES lines, $WORDS words"
    echo "      $RANGE_LABEL"
    if [ "$GOOD_LINES" -eq 60 ]; then
        echo "      Why: HumanLayer keeps its own root file under 60 lines. This profile is that band."
    else
        echo "      Why: Universal ideal in this skill is under 150 lines, inside the under-300 consensus."
    fi
    echo "      Fix: Move detail to references/. Do not add lines to reach a number."
    add_warning
else
    echo -e "   ${GREEN}✅ Good length${NC}: $LINES lines, $WORDS words"
fi

bullet_count=$(grep -cE '^[[:space:]]*[-*+][[:space:]]+' "$AGENTS_FILE" || true)
number_count=$(grep -cE '^[[:space:]]*[0-9]+[.)][[:space:]]+' "$AGENTS_FILE" || true)
bullet_count=${bullet_count:-0}
number_count=${number_count:-0}
INSTRUCTION_COUNT=$((bullet_count + number_count))
if [ "$INSTRUCTION_COUNT" -gt "$INSTRUCTION_BUDGET" ]; then
    echo -e "   ${YELLOW}⚠️  Instruction budget${NC}"
    echo "      Counted $INSTRUCTION_COUNT bullets and numbered steps (budget $INSTRUCTION_BUDGET)."
    echo "      Why: HumanLayer cites about 150-200 instructions for the whole prompt."
    echo "           A harness system prompt already uses about 50, which leaves about 100-150 for this file."
    echo "      Fix: Move task-specific steps to references/. Do not pad with extra bullets."
    add_warning
else
    echo -e "   ${GREEN}✅ Instruction count${NC}: $INSTRUCTION_COUNT (budget $INSTRUCTION_BUDGET)"
fi

echo ""
echo "📋 Section Check:"
# A section is a heading (## or deeper) outside code fences that contains the
# name as whole words. "Testing" and "Tests" count as Test; "Latest" does not.
has_section() {
    awk -v want="$1" '
        BEGIN { pattern = "(^|[^a-z])" tolower(want) "(s|ing)?([^a-z]|$)" }
        /^[ \t]*(```|~~~)/ { fence = !fence; next }
        fence || !/^##+[ \t]/ { next }
        tolower($0) ~ pattern { found = 1 }
        END { exit !found }
    ' "$AGENTS_FILE"
}

REQUIRED_SECTIONS=("Dev Setup" "Build" "Test" "Code Style")
for section in "${REQUIRED_SECTIONS[@]}"; do
    if has_section "$section"; then
        echo -e "   ${GREEN}✅ $section${NC}"
    else
        echo -e "   ${YELLOW}⚠️  Missing: $section${NC}"
        case "$section" in
            "Dev Setup")
                echo "      Add: ## Dev Setup"
                echo "           - Install: npm install"
                echo "           - Dev: npm run dev" ;;
            "Build")
                echo "      Add: ## Build"
                echo "           - Build: npm run build" ;;
            "Test")
                echo "      Add: ## Testing"
                echo "           - Run: npm test"
                echo "           - Coverage: npm run test:coverage" ;;
            "Code Style")
                echo "      Optional. HumanLayer says not to spend the file on style rules a linter can enforce."
                echo "      Add a heading only for conventions the linter does not cover." ;;
        esac
        add_warning
    fi
done

echo ""
echo "🔍 Quality Check:"

AI_WORDS=("delve" "tapestry" "crucial" "vibrant" "pivotal" "intricate" "testament")
FOUND_AI=""
for word in "${AI_WORDS[@]}"; do
    if grep -E -qi "(^|[^A-Za-z])${word}([^A-Za-z]|$)" "$AGENTS_FILE"; then
        if [ -n "$FOUND_AI" ]; then
            FOUND_AI="$FOUND_AI $word"
        else
            FOUND_AI="$word"
        fi
    fi
done

if [ -n "$FOUND_AI" ]; then
    echo -e "   ${YELLOW}⚠️  AI vocabulary detected${NC}"
    echo "      Found: $FOUND_AI"
    echo "      Filler. Plain words are shorter and clearer."
    echo "      Replacements:"
    echo "        delve → explore"
    echo "        crucial → important"
    echo "        vibrant → active"
    echo "        pivotal → key"
    add_warning
else
    echo -e "   ${GREEN}✅ No AI vocabulary${NC}"
fi

# Warn on @file.md imports in prose. Skip fences and inline code.
# CSS at-rules and the literal token @path are not imports.
tool_hits=$(awk '
    /^```/ { fence = !fence; next }
    fence { next }
    {
        line = $0
        while (match(line, /`[^`]*`/)) {
            line = substr(line, 1, RSTART - 1) substr(line, RSTART + RLENGTH)
        }
        if (line ~ /(^|[^A-Za-z0-9_])@[A-Za-z0-9_.\/-]+\.(md|mdx|markdown)([^A-Za-z0-9_]|$)/) print "file-import"
    }
' "$AGENTS_FILE" || true)
if [ -n "$tool_hits" ]; then
    echo -e "   ${YELLOW}⚠️  Tool file import${NC}"
    echo "      Found an @file.md import outside a code fence and outside inline code."
    echo "      Prefer a standard Markdown link in this file."
    echo "      A CLAUDE.md import such as @AGENTS.md belongs in the tool file, not here."
    add_warning
else
    echo -e "   ${GREEN}✅ Standard Markdown${NC}"
fi

echo ""
echo "🔗 Entrypoint Check:"
ENTRYPOINTS_FOUND=0
for companion_name in CLAUDE.md AGENT.md GEMINI.md; do
    if [ "$companion_name" = "$FILE_BASE" ]; then
        continue
    fi
    companion="$FILE_DIR/$companion_name"
    if [ -L "$companion" ]; then
        ENTRYPOINTS_FOUND=1
        if [ ! -e "$companion" ]; then
            echo -e "   ${YELLOW}⚠️  Broken symlink:${NC} $companion_name"
            echo "      It does not point at a file."
            echo "      Fix: ln -sfn $FILE_BASE $companion_name"
            echo "      Run that from: $FILE_DIR"
            add_warning
        elif [ "$companion" -ef "$AGENTS_FILE" ]; then
            echo -e "   ${GREEN}✅ $companion_name${NC} symlink to $FILE_BASE"
        else
            target=$(readlink "$companion" || true)
            echo -e "   ${YELLOW}⚠️  Symlink points elsewhere:${NC} $companion_name -> $target"
            echo "      Tool entrypoints must resolve to the same file as $FILE_BASE."
            echo "      Fix (after merging any unique rules into $FILE_BASE):"
            echo "        ln -sfn $FILE_BASE $companion_name"
            echo "      Run that from: $FILE_DIR"
            add_warning
        fi
    elif [ -f "$companion" ]; then
        ENTRYPOINTS_FOUND=1
        shared_lines=$(comm -12 \
            <(sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' "$AGENTS_FILE" | awk 'length($0) >= 20' | sort -u) \
            <(sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' "$companion" | awk 'length($0) >= 20' | sort -u) \
            | wc -l | tr -d ' ')
        shared_lines=${shared_lines:-0}
        if [ "$shared_lines" -ge 5 ]; then
            echo -e "   ${YELLOW}⚠️  Entrypoint repeats $FILE_BASE:${NC} $companion_name"
            echo "      $shared_lines identical lines of 20 or more characters."
            echo "      A copied file can drift, even when the title names $FILE_BASE."
            echo "      Keep a short pointer (@$FILE_BASE or a line that names ./$FILE_BASE) or a symlink."
            echo "      This script does not delete or rewrite $companion_name."
            add_warning
        elif grep -F -q "$FILE_BASE" "$companion"; then
            echo -e "   ${GREEN}✅ $companion_name${NC} points at $FILE_BASE"
            echo "      A pointer or import file is valid, including extra tool-specific lines below it."
        else
            echo -e "   ${YELLOW}⚠️  Entrypoint does not point at $FILE_BASE:${NC} $companion_name"
            echo "      A second copy of the rules can drift."
            echo "      Either name $FILE_BASE in that file (Claude Code: @$FILE_BASE;"
            echo "      Builder.io: one line that says to follow ./$FILE_BASE),"
            echo "      or symlink it: ln -sfn $FILE_BASE $companion_name"
            echo "      Run the symlink from: $FILE_DIR"
            echo "      This script does not delete or rewrite $companion_name."
            add_warning
        fi
    elif [ -e "$companion" ]; then
        ENTRYPOINTS_FOUND=1
        echo -e "   ${YELLOW}⚠️  Not a symlink to $FILE_BASE:${NC} $companion_name"
        echo "      Fix: replace it with: ln -sfn $FILE_BASE $companion_name"
        add_warning
    fi
done

if [ "$ENTRYPOINTS_FOUND" -eq 0 ]; then
    echo -e "   ${GREEN}✅ No duplicate entrypoints${NC} (CLAUDE.md, AGENT.md, and GEMINI.md absent)"
fi

is_pm_builtin() {
    case "$1:$2" in
        npm:install|npm:i|npm:ci|npm:uninstall|npm:remove|npm:rm|npm:update|npm:outdated|npm:ls|npm:list|npm:link|npm:unlink|npm:publish|npm:pack|npm:exec|npm:x|npm:init|npm:config|npm:cache|npm:help|npm:version|npm:root|npm:prefix|npm:bin|npm:docs|npm:doctor|npm:login|npm:logout|npm:whoami|npm:view|npm:search|npm:ping|npm:access|npm:owner|npm:explore|npm:fund|npm:audit|npm:set|npm:get|npm:run|\
        pnpm:install|pnpm:i|pnpm:add|pnpm:remove|pnpm:rm|pnpm:update|pnpm:up|pnpm:exec|pnpm:dlx|pnpm:init|pnpm:config|pnpm:store|pnpm:fetch|pnpm:import|pnpm:publish|pnpm:pack|pnpm:link|pnpm:unlink|pnpm:setup|pnpm:env|pnpm:root|pnpm:bin|pnpm:docs|pnpm:why|pnpm:list|pnpm:ls|pnpm:outdated|pnpm:rebuild|pnpm:deploy|pnpm:approve|pnpm:prune|pnpm:patch|pnpm:recursive|pnpm:run|pnpm:dedupe|pnpm:licenses|pnpm:create|pnpm:server|pnpm:catalog|\
        yarn:install|yarn:add|yarn:remove|yarn:init|yarn:config|yarn:cache|yarn:exec|yarn:dlx|yarn:npm|yarn:info|yarn:list|yarn:why|yarn:up|yarn:upgrade|yarn:pack|yarn:publish|yarn:link|yarn:unlink|yarn:run|yarn:plugin|yarn:constraints|\
        bun:install|bun:i|bun:add|bun:remove|bun:rm|bun:update|bun:init|bun:link|bun:unlink|bun:pm|bun:x|bun:create|bun:upgrade|bun:test)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

skip_reference() {
    case "$1" in
        ''|'.'|'..') return 0 ;;
        @*|*'*'*|*'?'*|*'['*|*']'*|*'$'*|*'<'*|*'>'*|*'{'*|*'}'*|*'|'*) return 0 ;;
        *' '*) return 0 ;;
        http:*|https:*|mailto:*|\#*) return 0 ;;
        '~'*|/*) return 0 ;;
        *) return 1 ;;
    esac
}

normalize_reference() {
    local p=$1
    p=${p%%#*}
    p=${p%%\?*}
    p=${p#./}
    p=$(printf '%s' "$p" | sed -E 's/:[0-9]+(-[0-9]+)?$//')
    printf '%s\n' "$p"
}

if [ "$AUDIT" -eq 1 ]; then
    echo ""
    echo "🧪 Audit Check:"
    echo "   Non-destructive: no commands are run, no files are changed."
    warnings_before_audit=$WARNINGS

    WORK=$(mktemp -d)
    # shellcheck disable=SC2064
    trap 'rm -rf "'"$WORK"'" || true' EXIT

    # A tool writes the lines between <!-- BEGIN:x --> and <!-- END:x -->, and
    # their paths can be relative to that tool's package. A block that never
    # ends is checked like the rest.
    awk '
        /^<!-- BEGIN:/ && !block { block = 1; held = "" }
        block { held = held $0 "\n"; if (/^<!-- END:/) { block = 0; held = "" } next }
        { print }
        END { printf "%s", held }
    ' "$AGENTS_FILE" > "$WORK/own"

    : > "$WORK/links"
    : > "$WORK/ticks"
    links=$(grep -oE '\[[^]]*\]\([^)[:space:]]+\)' "$WORK/own" || true)
    if [ -n "$links" ]; then
        printf '%s\n' "$links" | sed -E 's/.*\]\(([^)]+)\).*/\1/' >> "$WORK/links"
    fi
    ticks=$(grep -oE '`[^`]+`' "$WORK/own" || true)
    if [ -n "$ticks" ]; then
        printf '%s\n' "$ticks" | sed -E 's/^`//; s/`$//' >> "$WORK/ticks"
    fi

    report_missing_path() {
        echo -e "   ${YELLOW}⚠️  Missing path:${NC} $1"
        echo "      Looked in: $FILE_DIR"
        echo "      Fix: correct the path if the file moved."
        add_warning
    }

    if [ -s "$WORK/links" ]; then
        sort -u "$WORK/links" > "$WORK/links.uniq"
        while IFS= read -r raw_path || [ -n "$raw_path" ]; do
            path=$(normalize_reference "$raw_path")
            if skip_reference "$path"; then
                continue
            fi
            if [ -e "$FILE_DIR/$path" ]; then
                continue
            fi
            report_missing_path "$path"
        done < "$WORK/links.uniq"
    fi

    if [ -s "$WORK/ticks" ]; then
        sort -u "$WORK/ticks" > "$WORK/ticks.uniq"
        while IFS= read -r raw_path || [ -n "$raw_path" ]; do
            path=$(normalize_reference "$raw_path")
            if skip_reference "$path"; then
                continue
            fi
            case "$path" in
                */*) ;;
                *) continue ;;
            esac
            first=${path%%/*}
            if [ ! -e "$FILE_DIR/$first" ]; then
                continue
            fi
            if [ -e "$FILE_DIR/$path" ]; then
                continue
            fi
            report_missing_path "$path"
        done < "$WORK/ticks.uniq"
    fi

    : > "$WORK/code"
    awk '
        /^```/ { fence = !fence; next }
        fence { print }
    ' "$AGENTS_FILE" >> "$WORK/code"
    prose_ticks=$(awk '
        /^```/ { fence = !fence; next }
        fence { next }
        { print }
    ' "$AGENTS_FILE" | grep -oE '`[^`]+`' || true)
    if [ -n "$prose_ticks" ]; then
        printf '%s\n' "$prose_ticks" | sed -E 's/^`//; s/`$//' >> "$WORK/code"
    fi
    : > "$WORK/scripts"
    cmds=$(grep -oE '(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+[A-Za-z][A-Za-z0-9:_@./-]*' "$WORK/code" || true)
    if [ -n "$cmds" ]; then
        printf '%s\n' "$cmds" | while IFS= read -r cmd_line; do
            # shellcheck disable=SC2086
            set -f
            set -- $cmd_line
            set +f
            pm=$1
            if [ "${2:-}" = "run" ]; then
                script_name=${3:-}
            else
                script_name=${2:-}
            fi
            if [ -z "$script_name" ]; then
                continue
            fi
            if is_pm_builtin "$pm" "$script_name"; then
                continue
            fi
            if [ "${2:-}" = "run" ]; then
                printf 'run %s\n' "$script_name"
            else
                printf 'bare %s\n' "$script_name"
            fi
        done >> "$WORK/scripts"
    fi

    if [ -s "$WORK/scripts" ]; then
        sort -u "$WORK/scripts" > "$WORK/scripts.uniq"
        pkg_json="$FILE_DIR/package.json"
        bin_dir="$FILE_DIR/node_modules/.bin"
        need_jq=0
        if grep -q '^run ' "$WORK/scripts.uniq"; then
            need_jq=1
        fi
        jq_ok=0
        if [ "$need_jq" -eq 1 ]; then
            if [ ! -f "$pkg_json" ]; then
                echo -e "   ${YELLOW}⚠️  No package.json next to the file${NC}"
                echo "      Cannot verify 'npm|pnpm|yarn|bun run' script names."
                add_warning
            elif ! command -v jq >/dev/null 2>&1; then
                echo -e "   ${YELLOW}⚠️  jq is not installed${NC}"
                echo "      Skipped package.json script check. Install jq and re-run --audit."
                add_warning
            elif ! jq -e . "$pkg_json" >/dev/null 2>&1; then
                echo -e "   ${YELLOW}⚠️  package.json is not valid JSON${NC}"
                echo "      Skipped script check until it parses."
                add_warning
            else
                jq_ok=1
            fi
        elif [ -f "$pkg_json" ] && command -v jq >/dev/null 2>&1 && jq -e . "$pkg_json" >/dev/null 2>&1; then
            jq_ok=1
        fi
        while IFS= read -r script_line || [ -n "$script_line" ]; do
            kind=${script_line%% *}
            script_name=${script_line#* }
            has_script=0
            if [ "$jq_ok" -eq 1 ] && jq -e --arg s "$script_name" '(.scripts // {}) | has($s)' "$pkg_json" >/dev/null; then
                has_script=1
            fi
            if [ "$kind" = "run" ]; then
                if [ "$jq_ok" -eq 1 ] && [ "$has_script" -eq 0 ]; then
                    echo -e "   ${YELLOW}⚠️  Script not in package.json:${NC} $script_name"
                    echo "      '$script_name' is used with run, so it has to be a package.json script."
                    add_warning
                fi
                continue
            fi
            if [ "$has_script" -eq 1 ]; then
                continue
            fi
            if [ -e "$bin_dir/$script_name" ]; then
                continue
            fi
            if [ -d "$bin_dir" ]; then
                echo -e "   ${YELLOW}⚠️  Not installed beside the file:${NC} $script_name"
                echo "      node_modules/.bin exists and has no '$script_name'."
                echo "      Bare package-manager commands are skipped when node_modules is absent."
                add_warning
            fi
        done < "$WORK/scripts.uniq"
    fi

    headings=$(grep -E '^#{1,6}[[:space:]]+' "$AGENTS_FILE" || true)
    if [ -n "$headings" ]; then
        dups=$(printf '%s\n' "$headings" | sed -E 's/^#{1,6}[[:space:]]+//; s/[[:space:]]+$//' | sort | uniq -d || true)
        if [ -n "$dups" ]; then
            printf '%s\n' "$dups" > "$WORK/heading-dups"
            while IFS= read -r heading || [ -n "$heading" ]; do
                echo -e "   ${YELLOW}⚠️  Duplicate heading:${NC} $heading"
                echo "      Fix: keep one section and merge the other into it."
                add_warning
            done < "$WORK/heading-dups"
        fi
    fi

    bullets=$(grep -E '^[[:space:]]*([-*]|[0-9]+[.)])[[:space:]]+' "$AGENTS_FILE" || true)
    if [ -n "$bullets" ]; then
        printf '%s\n' "$bullets" | sed -E 's/^[[:space:]]*([-*]|[0-9]+[.)])[[:space:]]+//; s/[[:space:]]+$//; s/[[:space:]]+/ /g' > "$WORK/bullets"
        bullet_dups=$(sort "$WORK/bullets" | uniq -d || true)
        if [ -n "$bullet_dups" ]; then
            printf '%s\n' "$bullet_dups" > "$WORK/bullet-dups"
            while IFS= read -r bullet || [ -n "$bullet" ]; do
                echo -e "   ${YELLOW}⚠️  Duplicate bullet:${NC} $bullet"
                echo "      Fix: keep the bullet in one section."
                add_warning
            done < "$WORK/bullet-dups"
        fi

        : > "$WORK/pos"
        : > "$WORK/neg"
        while IFS= read -r bullet || [ -n "$bullet" ]; do
            key=$(printf '%s' "$bullet" | tr '[:upper:]' '[:lower:]')
            neg=0
            case "$key" in
                "don't "*) neg=1; key=${key#"don't "} ;;
                "dont "*) neg=1; key=${key#dont } ;;
                "do not "*) neg=1; key=${key#do not } ;;
                "never "*) neg=1; key=${key#never } ;;
                "avoid "*) neg=1; key=${key#avoid } ;;
            esac
            key=$(printf '%s' "$key" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
            if [ -z "$key" ]; then
                continue
            fi
            if [ "$neg" -eq 1 ]; then
                printf '%s\n' "$key" >> "$WORK/neg"
            else
                printf '%s\n' "$key" >> "$WORK/pos"
            fi
        done < "$WORK/bullets"

        if [ -s "$WORK/pos" ] && [ -s "$WORK/neg" ]; then
            conflicts=$(grep -Fxf "$WORK/pos" "$WORK/neg" | sort -u || true)
            if [ -n "$conflicts" ]; then
                printf '%s\n' "$conflicts" > "$WORK/conflicts"
                while IFS= read -r conflict || [ -n "$conflict" ]; do
                    echo -e "   ${YELLOW}⚠️  Possible contradiction:${NC} $conflict"
                    echo "      A bullet says to do this and another says not to."
                    echo "      Fix: keep one rule."
                    add_warning
                done < "$WORK/conflicts"
            fi
        fi
    fi

    bloat=$(awk -v budget="$SECTION_LINE_BUDGET" '
        function flush() {
            if (heading != "" && section_lines > budget) {
                printf "%s\t%d\n", heading, section_lines
            }
        }
        /^#{1,6}[[:space:]]/ {
            flush()
            heading = $0
            sub(/^#{1,6}[[:space:]]+/, "", heading)
            section_lines = 0
            next
        }
        { section_lines++ }
        END { flush() }
    ' "$AGENTS_FILE")
    if [ -n "$bloat" ]; then
        printf '%s\n' "$bloat" > "$WORK/bloat"
        while IFS="$(printf '\t')" read -r heading section_lines || [ -n "$heading" ]; do
            echo -e "   ${YELLOW}⚠️  Bloated section:${NC} $heading ($section_lines lines)"
            echo "      Over $SECTION_LINE_BUDGET lines. HumanLayer's whole root file is under 60 lines."
            echo "      Move this section to references/ and leave a short rule plus a link."
            add_warning
        done < "$WORK/bloat"
    fi

    if [ "$WARNINGS" -eq "$warnings_before_audit" ]; then
        echo -e "   ${GREEN}✅ No audit findings${NC}"
    fi
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📊 Validation Summary:"
echo "   Words: $WORDS"
echo "   Lines: $LINES"
echo "   $RANGE_LABEL"
echo "   Errors: $ERRORS"
echo "   Warnings: $WARNINGS"
echo ""

if [ "$ERRORS" -gt 0 ]; then
    echo -e "${RED}❌ VALIDATION FAILED${NC}"
    echo ""
    echo "Next steps:"
    echo "  1. Fix the errors listed above"
    echo "  2. Re-run: ./scripts/validate-agents-md.sh $AGENTS_FILE"
    echo "  3. Only proceed when validation passes"
    exit 1
elif [ "$WARNINGS" -gt 0 ]; then
    echo -e "${YELLOW}⚠️  VALIDATION PASSED WITH WARNINGS${NC}"
    echo ""
    echo "Consider addressing warnings for best results."
    exit 0
else
    echo -e "${GREEN}✅ VALIDATION PASSED${NC}"
    echo ""
    echo "Your AGENTS.md is ready for use with AI coding agents."
    exit 0
fi
