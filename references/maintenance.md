# Maintenance & Audit

Use this when `AGENTS.md` already exists. Creation copies a template. Maintenance edits the file that is already there.

`AGENTS.md` is the canonical file. [agents.md](https://agents.md/) treats it as living documentation: update it when commands or layout change. [HumanLayer](https://www.humanlayer.dev/blog/writing-a-good-claude-md) says the file is in every session, so a stale or bloated line costs more than a stale paragraph in a README.

## When to maintain

- A build, test, lint, or install command changed
- A directory, package, or doc path moved
- A convention changed (package manager, formatter, branch policy)
- An audit reported drift

Do not start over from `templates/` for any of those. A rewrite drops rules that were still true and invites padding.

## Surgical update

1. Read `AGENTS.md` and note the headings.
2. Run `scripts/gather-context.sh` if the stack may have changed. Use it as evidence. Do not paste its whole report into `AGENTS.md`.
3. Change only the fact that drifted: the command, the path, the directory name, or the convention.
4. Keep heading order and the sentences that are still true.
5. If a section grew past 60 lines, replace the body with a few rules and a relative link to `references/<topic>.md`. HumanLayer's whole root file is under 60 lines, so one section that long does not belong inline.
6. Re-run validation until it exits 0.

```bash
scripts/validate-agents-md.sh AGENTS.md
scripts/audit-agents-md.sh AGENTS.md
```

Pass `--profile minimal` for a small repo. Otherwise the default budget applies. There is no profile marker in the file.

## Audit checks

`scripts/audit-agents-md.sh` is `validate-agents-md.sh --audit`. It does not create, edit, or delete files, and it does not run the project's build, test, or install commands.

Always on, even without `--audit`:

- Line count against the profile (`wc -l`). Words are printed and not scored.
- Bullets and numbered steps. HumanLayer cites about 150-200 instructions for the whole prompt, and a harness prompt already uses about 50. That leaves about 100-150 for this file. The check warns above 150.
- Required sections this skill generates: Dev Setup, Build, Test, Code Style. The agents.md spec itself requires no headings.
- AI-vocabulary triggers and `@path` / `@import` / `@include`.
- Entrypoints beside the file: `CLAUDE.md`, `AGENT.md`, `GEMINI.md`.

With `--audit`:

- Local markdown links and backtick paths that do not exist next to the file. URLs, home paths, absolute paths, and `[placeholders]` are skipped.
- `npm` / `pnpm` / `yarn` / `bun` script names missing from the adjacent `package.json`. Package-manager builtins such as `install` are skipped. This needs `jq`. If `jq` is missing, the script warns and continues.
- Duplicate headings, duplicate bullets, and a bullet that both prescribes and forbids the same rule (`Use semicolons` and `Don't use semicolons`).
- Any section over 60 lines.

Findings are warnings (exit 0) unless a structural error is also present (exit 1).

## One source of truth

[Builder.io](https://www.builder.io/blog/agents-md) says a tool that does not read `AGENTS.md` yet can use a short pointer file. That is the main suggestion. A symlink is the optional extra, and the article does not show an `ln` command:

```markdown
# CLAUDE.md

Strictly follow the rules in ./AGENTS.md
```

Claude Code's docs use an import, and tool-specific lines may follow it:

```markdown
@AGENTS.md
```

The [agents.md](https://agents.md/) FAQ shows a symlink for the older filename `AGENT.md`: `ln -s AGENTS.md AGENT.md`. `ln -sfn` is the macOS and Linux form that replaces an existing symlink. Run it from the directory that contains `AGENTS.md`.

A regular file that names `AGENTS.md` is a pointer, not a failure. A regular file that does not name it is a second copy and can drift. The validator warns and does not delete the copy. Merge any unique rules into `AGENTS.md` first, then either add a pointer line or replace the file with a symlink.

Absent entrypoints are fine. Do not create them unless a tool in this repo still looks up that name.

Format-specific files such as `.cursorrules` are not symlinks. They are a different format. Migrate them with `references/migration-guide.md`, then delete the old file.

## What not to do

- Do not add filler so a short file looks closer to 150 lines. Shorter is better when the commands and conventions are already there.
- Do not execute repo commands from the validator. Confirm a command by reading the manifest (`package.json`, `Makefile`, `pyproject.toml`) or by running it yourself when you mean to.
- Do not duplicate `AGENTS.md` into a tool file. Point at it, or symlink.
