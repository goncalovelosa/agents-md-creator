#!/bin/bash
# Non-destructive AGENTS.md audit: length, structure, symlinks, and drift.
# Usage: audit-agents-md.sh [--profile NAME] [path/to/AGENTS.md]
#
# Forwards every argument to validate-agents-md.sh --audit.
# Does not create, edit, delete, or execute project files.

set -euo pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec "$SCRIPT_DIR/validate-agents-md.sh" --audit "$@"
