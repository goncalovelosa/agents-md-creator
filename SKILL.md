---
name: agents-md-creator
description: |
  Create, audit, and maintain AGENTS.md files for AI coding agents. Use when:
  (1) Creating AGENTS.md for new projects, (2) Surgically updating an existing
  AGENTS.md when commands, paths, or conventions change, (3) Auditing drift
  (stale commands, missing paths, duplicate or contradictory rules, bloated
  sections), (4) Checking that CLAUDE.md, AGENT.md, or GEMINI.md is a symlink
  to AGENTS.md, (5) Setting up context for Claude Code/Codex/Cursor/Aider,
  (6) Migrating from .cursorrules or CLAUDE.md. Detects project structure,
  generates files with progressive disclosure, and validates against the
  line limits in the cited sources.
---

# AGENTS.md Creator

Generate and maintain AGENTS.md files for AI coding agents.

If `AGENTS.md` already exists, use [Maintenance & Audit](#maintenance--audit). Do not copy a template over it.

## Workflow Checklist

Copy and check off as you progress:

- [ ] **1. Gather Context:** Run `scripts/gather-context.sh [project-path]`
- [ ] **2. Choose Template:** Select from `templates/` based on project type
- [ ] **3. Generate:** Copy template to project root as `AGENTS.md`
- [ ] **4. Customize:** Add project-specific details
- [ ] **5. Validate:** Run `scripts/validate-agents-md.sh AGENTS.md`
- [ ] **6. Fix Issues:** Address errors from validation
- [ ] **7. Re-validate:** Repeat until validation passes ⚠️
- [ ] **8. Commit:** Add AGENTS.md to version control

**⚠️ Only proceed to next step when validation passes.**

## Quick Start

```bash
# 1. Gather project context
./scripts/gather-context.sh /path/to/project

# 2. Use standard template
cp templates/standard.md /path/to/project/AGENTS.md

# 3. Edit with project details
vim /path/to/project/AGENTS.md

# 4. Validate
./scripts/validate-agents-md.sh /path/to/project/AGENTS.md

# 5. Fix errors and re-validate until it passes
```

## Validation Loop Pattern

This skill enforces a strict validation loop:

```
Generate → Validate → Fix → Validate → Repeat until ✅
```

**Never skip validation.** AI agents perform better with validated AGENTS.md files.

## Templates

| Template | Profile | Clean lines | Best For |
|----------|---------|------------|----------|
| `minimal.md` | `minimal` | <=60 | Small projects, quick setup |
| `standard.md` | `standard` | <=150 | Most projects |
| `monorepo-root.md` | `monorepo-root` | <=150 | Multi-package root (map, not a second manual) |
| `monorepo-package.md` | `monorepo-package` | <=150 | Package-specific |

Line budgets (same strings the validator prints):

- `minimal: <=60 lines (warn above 60, error at 300)`
- `standard: <=150 lines (warn above 150, error at 300)`
- `monorepo-root: <=150 lines (warn above 150, error at 300)`
- `monorepo-package: <=150 lines (warn above 150, error at 300)`
- `auto: <=150 lines (warn above 150, error at 300)`

Monorepo profiles share the universal 150/300 budget. [agents.md](https://agents.md/) uses nested files so the root stays a map; it does not ask for a larger root. There is no word target. Do not pad.

**Selection guide:**
- Single project with <10 files → `minimal.md`
- Single project with >10 files → `standard.md`
- Monorepo root → `monorepo-root.md`
- Monorepo package → `monorepo-package.md`

## Scripts

### gather-context.sh

Detects project metadata:
- Structure (monorepo vs single)
- Package manager (npm/yarn/pnpm/bun/pip/cargo/go)
- Tech stack (Node.js/Python/Go/Rust)
- CI/CD (GitHub Actions/GitLab CI/Jenkins)
- Existing AI configs (.cursorrules/CLAUDE.md)

```bash
./scripts/gather-context.sh [project-path]
```

**Output:** Prints context to terminal (optionally save to `.agents-md-context.json`)

### interview.sh

Interactive prompts for customization:
- Primary tasks (feature dev, bug fixes, refactoring)
- Code style preferences
- Testing requirements
- Safety boundaries
- Dos and Don'ts

```bash
./scripts/interview.sh              # Interactive
./scripts/interview.sh --non-interactive  # Use defaults
```

### validate-agents-md.sh

Validates against the cited line limits and this skill's required sections:
- ✅ Lines (`wc -l`). Words are printed and not scored
- ✅ Instruction-like lines (bullets and numbered steps) against a budget of 150
- ✅ Required sections (Dev Setup, Build, Test, Code Style)
- ✅ No AI vocabulary triggers
- ✅ Standard Markdown only
- ✅ `CLAUDE.md`, `AGENT.md`, and `GEMINI.md` are symlinks when present
- ✅ Actionable error messages

```bash
./scripts/validate-agents-md.sh AGENTS.md
./scripts/validate-agents-md.sh --profile minimal AGENTS.md
./scripts/audit-agents-md.sh AGENTS.md
```

**Exit codes:**
- `0` = Pass (or pass with warnings)
- `1` = Fail (errors must be fixed)

## Best Practices

### Length Guidelines

The sources limit **lines and instructions**, not words. None of them define a fixed word band.

- [HumanLayer](https://www.humanlayer.dev/blog/writing-a-good-claude-md) (applies the same rules to `AGENTS.md`): frontier models follow about 150-200 instructions, and a coding-agent system prompt already uses about 50 of them. Consensus is **under 300 lines**, shorter is better, and their own root file is **under 60 lines**. Less instruction text is better. Task-specific detail belongs in other files.
- [agents.md](https://agents.md/): no required headings and no length number. Nested `AGENTS.md` files cover monorepo packages. The closest file wins.
- [Builder.io](https://www.builder.io/blog/agents-md): keep the file small and scoped. Grow it when a repeated mistake shows up, not to fill a quota.

This skill turns that into profiles:

- **minimal:** <=60 lines, the HumanLayer root-file example
- **standard, monorepo-root, monorepo-package, auto:** <=150 lines (universal ideal in this skill, inside the under-300 consensus)
- **Error at 300 lines** for every profile
- **Warning above 150 instruction-like lines** in the file (the low end of the whole-prompt budget)

**If too long:** move detailed docs to `references/` and leave a short rule plus a link. Do not add filler.

### Progressive Disclosure

```
your-project/
├── AGENTS.md          # Universal rules (<150 lines)
└── references/
    ├── api-guide.md   # API-specific details
    ├── testing.md     # Testing patterns
    └── style.md       # Detailed style guide
```

**Rule:** Keep references one level deep only. Agents struggle with multi-hop navigation.

### Required Sections

Every AGENTS.md should have:

1. **Project overview** - One sentence + tech stack
2. **Dev Setup** - Install, run, build commands
3. **Build & Test** - How to verify changes
4. **Code Style** - Essential conventions only
5. **Testing** - Run tests, coverage requirements

### What to Include

✅ **Do include:**
- Specific commands (`pnpm install`, `npm test`)
- Project-specific conventions
- Non-obvious gotchas
- Architecture decisions
- Tool preferences

❌ **Don't include:**
- Basic concepts (what is TypeScript)
- Generic advice (write clean code)
- Auto-generated content
- Tool-specific syntax (`@path`, `{{template}}`)

## Examples

Real AGENTS.md files for reference:

- `references/examples/node-api.md` - Node.js REST API (174 words, 55 lines)
- `references/examples/react-frontend.md` - React dashboard (159 words, 52 lines)
- `references/examples/go-cli.md` - Go CLI tool (143 words, 52 lines)

Counts are `wc -w` and `wc -l` on the whole file.

## Validation Patterns

### Common Errors & Solutions

| Error | Solution |
|-------|----------|
| Over 300 lines | Move task guides to `references/` and leave a link |
| Above the profile line range | Same fix. Do not pad the short profiles up to the ceiling |
| More than 150 bullets or numbered steps | Move task-specific steps to `references/` |
| Missing: Dev Setup | Add `## Dev Setup` with install command |
| Missing: Testing | Add `## Testing` with test command |
| AI vocabulary detected | Replace "delve" → "explore", "crucial" → "important" |
| Tool-specific syntax | Remove `@path`, use standard Markdown links |

### Error Message Format

Validation errors are actionable:

```
❌ Missing: Testing
   Add: ## Testing
        - Run: npm test
        - Coverage: npm run test:coverage
```

**Not:** "Validation failed" (vague, unhelpful)

## Maintenance & Audit

Use this when `AGENTS.md` already exists. Keep its headings and the rules that are still true. Do not regenerate from a template.

- [ ] **1. Audit:** `scripts/audit-agents-md.sh AGENTS.md` (add `--profile` only to override the file marker)
- [ ] **2. Refresh context if the stack changed:** `scripts/gather-context.sh [project-path]`
- [ ] **3. Patch facts in place:** commands, paths, directories, conventions. Leave the rest of the section alone
- [ ] **4. Fix drift:** stale commands, missing paths, duplicate headings or bullets, a bullet that says to do something and another that says not to
- [ ] **5. Un-bloat:** a section over 60 lines becomes a short rule plus a link under `references/`
- [ ] **6. One source of truth:** `AGENTS.md` is canonical. If `CLAUDE.md`, `AGENT.md`, or `GEMINI.md` is a real file, merge any unique rules in, then replace the copy with a symlink. The script only reports; it does not delete
- [ ] **7. Re-validate** until the command exits 0
- [ ] **8. Commit** the file and the symlink

```bash
# From the directory that contains AGENTS.md, after merging unique rules:
ln -sfn AGENTS.md CLAUDE.md
ln -sfn AGENTS.md AGENT.md
```

`ln -sfn` is the same on macOS and Linux. Details, including what the audit checks and what it refuses to run, are in `references/maintenance.md`.

## Compatibility

Works with all AI coding agents:
- Claude Code
- Codex
- Cursor
- Aider
- OpenCode
- Windsurf
- Any agent that reads project context

## Research Base

Built on research from:
- [agents.md](https://agents.md/) - used by 60k+ open-source projects
- [HumanLayer](https://www.humanlayer.dev/blog/writing-a-good-claude-md) - AI instruction limits
- [Builder.io](https://www.builder.io/blog/agents-md) - Best practices
- Skill creation patterns - Progressive disclosure, validation loops

See `references/best-practices.md` for full synthesis.

## References

- `best-practices.md` - Complete research synthesis
- `section-guide.md` - When to use each section
- `template-guide.md` - Customizing templates
- `migration-guide.md` - Migrate from .cursorrules, etc.
- `patterns.md` - Common AGENTS.md patterns
- `agent-quirks.md` - Tool-specific behaviors
- `workflow-patterns.md` - Validation loops, checklists
- `maintenance.md` - Surgical updates, audit, symlinks
- `examples/` - Real AGENTS.md files
