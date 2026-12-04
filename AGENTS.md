# AGENTS.md

Notes for an AI agent changing this repo. `README.md` explains how to use the tool; this file explains how it fits together and how to
change it without breaking it. Keep it short and free of anything private: the repo is public.

## Scripts may be running while you edit

The TUI (`rvw`) and background reviews are bash scripts that bash reads incrementally. Editing one in place can corrupt a run that
is going on. Write the new content to `<file>.new`, copy the mode, then `mv` it over the original (atomic). Do not kill other
people's processes to make an edit safe.

## Map

Plain bash (3.2 compatible) plus `gh`, `jq`, `fzf`, the AI CLI (`CLAUDE_BIN`). No build, no package. Every script needs `REPO_CFG`
(a file name in `repos/`, without `.env`); `rvw` picks it itself when there is one repo.

| Script | Job |
|---|---|
| `lib.sh` | sourced by all: loads `repos/<name>.env`, then `config.env`; `pfx`, fail counters, `prbase` (the last commit I handled), `auto_event` |
| `list-prs` | the queue: `<pr> <sha> <NEW\|UPDATED> <base> <author> <opened> <title>`; skips my PRs, handled commits, PRs with my pending draft |
| `review <pr> [sha] [base]` | one AI run in a temporary worktree at the PR commit; writes `data/out/<repo>/<pr>/<sha8>.json` and posts nothing |
| `fetch-context` | re-review only: my unresolved threads (`.threads.json`) and the diff since my last review (`.delta.diff`) |
| `post [-n] [-e mode]` | turns a result into a plain comment, a draft, or a submitted review; records it in `posted.jsonl` |
| `submit-draft`, `list-drafts` | act on / list my pending reviews on GitHub |
| `rvw-inbox` | `list-prs` -> `review` -> `post` per PR, `MAX_PARALLEL` at a time, one run per repo (lock) |
| `schedule` | timers for `rvw-inbox` (LaunchAgent on macOS, crontab on Linux) |
| `rvw` | the TUI and the front door of the other commands; its internal modes are `--list`, `--key`, `--do`, ... called through fzf `transform`/`execute` |
| `guard-gh` | hook that blocks every GitHub write from inside a review |
| `clean-report`, `diff-lines`, `usage`, `posted`, `clear` | small helpers |
| `prompt.md`, `templates/` | what the AI is told and the report format (Indonesian output, English headings) |

Flow of an inbox run: `list-prs` (plan) -> per PR `review` (retries `MAX_TRIES`) -> `post -e $POST_EVENT` (draft by default). Exit
codes that mean something: `75` busy (another review of that PR), `76` stale (the PR moved on), `64` bad setting, `3` a pending
draft already exists, `4` the text names a private file, `2` the run stopped after two failures in a row. 75 and 76 are not failures.

State lives in `data/` (git-ignored): `state/<repo>/<pr>` = commit handled, `out/<repo>/` = results, logs, `posted.jsonl`,
`jobs/<repo>/` = TUI state (`model`, `plugins`, one dir per job), `locks/`, `wt/` = review worktrees. `rm data/state/<repo>/<pr>` makes a
PR be reviewed again.

## Configuration

- Every setting is `: "${VAR=default}"` (assign only when unset). Precedence: environment at run time, then `repos/<name>.env`,
  then `config.env`. An empty value is a value: decide in code what empty means.
- `lib.sh` is sourced by every script and runs with `set -eu` (`rvw` turns `-e` off after sourcing it). A failing command in a
  `$(...)` can end the whole script silently: check the exit code where it matters.
- New settings go in `config.env` (default), `repos/_example.env.example` (commented example) and the README config table.

## What a review runs with

- A repo may set `CLAUDE_CONFIG_DIR` in `repos/<name>.env`: the AI then reads that dir, not `~/.claude`. Such a dir can mix
  symlinks (for example `CLAUDE.md`, `skills`) with its own copies (`settings.json`, `plugins/`), so `enabledPlugins` and installed
  plugins can differ between the two. Look in the dir the review really uses before reasoning about plugins or skills.
- `rvw` `m` (the focused PR, `data/jobs/<repo>/pr/<pr>/`) and `M` (every PR, `data/jobs/<repo>/`) keep the model and the plugin overrides (`model`,
  `plugins`: the plugins flipped there, always explicit, as `on name` / `off name`; a PR's own entry wins). Only reviews started from `rvw` use them, a timer does not and passes them as `MODEL`, `PLUGINS_ON`, `PLUGINS_OFF`. `review` puts the plugins into `enabledPlugins`
  of `--settings`, which wins over the config. `MODEL` must be in `MODELS`; it sets every `ANTHROPIC_*MODEL` variable.
- The plugin list in `m` is read from `$CLAUDE_CONFIG_DIR/settings.json` (`~/.claude` when unset): the config the review runs with.
- A re-review gets the unresolved threads, the text of my last review/comment (`.previous.md`, for findings that had no thread) and the diff since my last review (the whole PR diff when that one is unusable:
  rebase, force-push, base merged in). `post` replies to threads that are `fixed` (the reply starts with `**Fixed:**`), and turns no finding into an inline comment when it repeats
  a thread that is still open: one within 3 lines of it, or one whose body starts with `**Masih open:**` in a file that has such a thread (the
  AI writes every partial/open thread, and every earlier Findings point without a thread that is still open, as a `**Masih open:**` finding (an open Suggestion stays a suggestion; `fetch-context` cuts the notes `post` added from `.previous.md` so the AI does not copy them); a fixed earlier finding
  that had no thread is a `**Fixed:**` bullet in Verified). Not covered: resolved threads. A filter written with `a and b | not` in jq means
  `(a and b) | not`: group with parentheses and test an outside-the-diff case.
- Inline comments only go on lines that are in the PR diff; the rest of the findings stay in the report body.

## Testing

- Test in an isolated copy of the tool (a scratch directory) with fake `gh` and `claude` stubs. Never run a real review or a real
  post to test a change: reviews cost many tokens and posts are visible to other people.
- To try `rvw`, run it in `tmux` and read the screen with `tmux capture-pane`. Use a wide terminal: the header adapts to the width.
- `post -n` and `submit-draft -n` are dry runs, safe against real data.

## Shell traps seen here

- `$(...)` trims trailing spaces: append a sentinel (`x`) and strip it when the spaces matter.
- Inside `$(...)` `tput` does not see the terminal: read the width with `stty size </dev/tty`.
- A failed `<file` redirect is reported by the shell, so `2>/dev/null` on the command does not hide it.
- Do not assume bash 4: macOS ships bash 3.2 (an empty array under `set -u` needs `${a[@]+"${a[@]}"}`) and BSD `sed` (`-E`, no `\|`).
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
