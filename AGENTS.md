# AGENTS.md

Notes for an AI agent changing this repo. `README.md` explains how to use the tool; this file explains how to change it without
breaking it. Keep it short and free of anything private: the repo is public.

## Scripts may be running while you edit

The TUI (`rvw`) and background reviews are bash scripts that bash reads incrementally. Editing one in place can corrupt a run that
is going on. Write the new content to `<file>.new`, copy the mode, then `mv` it over the original (atomic). Do not kill other
people's processes to make an edit safe.

## Configuration

- Every setting is `: "${VAR=default}"` (assign only when unset). Precedence: environment at run time, then `repos/<name>.env`,
  then `config.env`. An empty value is a value: decide in code what empty means.
- `lib.sh` is sourced by every script and runs with `set -eu`. A failing command in a `$(...)` can end the whole script silently:
  check the exit code where it matters.
- New settings go in `config.env` (default), `repos/_example.env.example` (commented example) and the README config table.

## Testing

- Test in an isolated copy of the tool (a scratch directory) with fake `gh` and `claude` stubs. Never run a real review or a real
  post to test a change: reviews cost many tokens and posts are visible to other people.
- To try `rvw`, run it in `tmux` and read the screen with `tmux capture-pane`. Use a wide terminal: the header adapts to the width.
- `post -n` and `submit-draft -n` are dry runs, safe against real data.

## Shell traps seen here

- `$(...)` trims trailing spaces: append a sentinel (`x`) and strip it when the spaces matter.
- Inside `$(...)` `tput` does not see the terminal: read the width with `stty size </dev/tty`.
- A failed `<file` redirect is reported by the shell, so `2>/dev/null` on the command does not hide it.
- Do not assume bash 4: macOS ships bash 3.2 (an empty array under `set -u` needs `${a[@]+"${a[@]}"}`).
- The interactive shell may be zsh while the scripts are bash: unquoted variables do not split in zsh.

## Language and privacy

- Messages, errors and comments are in English. Only the text of a review that is posted is Indonesian, with English headings.
- Never put real repository names, people's logins, local paths or secrets in a tracked file. They belong in `repos/*.env`
  (git-ignored) or in the environment. Examples use fictional names.
- A posted review must not name private local files or tools (`AGENTS.local.md`, `CLAUDE.local.md`, `local-docs/`, this tool).
  `prompt.md` forbids it and `post` refuses non-draft modes if the text slips.

## Safety

- The AI inside a review may only read GitHub: `guard-gh` blocks writes. Keep it that way.
- `auto` approves in the owner's name. Changes to `auto_event` in `lib.sh` must fail closed: when the PR state cannot be read or
  evaluated, the result is a comment, never an approve.
- Drafts are the default: nothing reaches other people until the owner submits it.

## Commits

One line, no body, no `Co-Authored-By` or other attribution trailer, in the form `type(scope): subject` (`feat`, `fix`, `docs`).
Do not push, and do not rewrite pushed history, unless asked.
