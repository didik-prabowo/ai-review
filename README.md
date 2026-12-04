# ai-review

AI-assisted pull request review for GitHub. It picks the PRs that need your review, runs an AI review in an isolated
worktree, and posts the result as a comment, a draft, or a review that you choose. Re-reviews check whether your earlier
feedback was fixed.

![Queue: the PRs waiting for your review on the left, the AI report of the selected PR on the right](docs/tui-queue.png)

<table>
<tr>
<td><img src="docs/tui-history.png" alt="History: one row per PR, one child per review, with the tokens each review used"></td>
<td><img src="docs/tui-drafts.png" alt="Drafts: reviews that wait for you to submit them"></td>
</tr>
</table>

_The screenshots use dummy data: a made-up repo, people and PRs._

Status: manual runs and the TUI (`rvw`) are in daily use on real PRs: reviews (with sub-agents), posts in every mode, the
inbox, and submitting drafts. `post -e auto`
and `submit-draft ... auto` (which can approve) have only been tested against a fake `gh`, so try them on one PR while
watching it.

## Requirements

- `gh` logged in (`gh auth status`), `jq`, `git`, `perl`, `awk`, `column`, macOS `date`
- `fzf` 0.60 or newer, only for the TUI (`rvw`)
- An AI CLI set in `CLAUDE_BIN` (default `claude`; a wrapper script works too, e.g. one that points the CLI at a gateway)
- A local clone of the reviewed repo at the `TARGET` path (see `repos/<name>.env`)

## How it works

```
list-prs  ->  review  ->  post
              (AI, in a temporary worktree)   (you choose the mode, see Post modes)
```

1. `list-prs` picks PRs (newest first) that are review-requested to you or that you have reviewed before, whose author is
   on the team list, and that have not been handled at their latest commit. Status is `NEW` (never handled by you) or
   `UPDATED` (new commits since your last review, post, or comment). With `INCLUDE_UNREQUESTED=1` it also picks the open PRs of
   every `TEAM_AUTHORS` login that nobody requested your review on.
2. `review` creates a temporary worktree at the PR commit, copies configured local-only files (ignored by git, such as
   local skills), runs the AI with `prompt.md` plus the report template, and writes the result as JSON. It posts nothing. The AI follows
   the review skill as written: when the skill (or a skill it routes to, such as `pr-review-protocol`) calls for more than
   one agent or pass, each one runs as its own sub-agent (the live view shows their steps indented with `↳`); a skill that
   calls for one reviewer runs alone. Sub-agents only read and report, and the main agent alone writes the result.
3. `post` sends that JSON to GitHub: the report as the body, findings with confidence >= `MIN_CONF`, and, in the review
   modes, replies to your earlier threads that are now fixed (`UPDATED` only).

The main scripts (`list-prs`, `review`, `post`, `fetch-context`) need `REPO_CFG`, the name of a file in `repos/` without
`.env`. `posted` and the small helpers do not. The examples use `myrepo`.

## One command: `rvw`

`rvw` opens the TUI; with a command it runs the matching tool: `rvw review <pr>`, `rvw post -e draft <pr>`,
`rvw submit <pr> approve`, `rvw drafts`, `rvw posted`, `rvw prs`, `rvw clear`, `rvw inbox`, `rvw schedule` and `rvw usage` (`rvw help` lists them).
The examples in this README use that form. With a single file in `repos/` the repo is picked for you; otherwise set
`REPO_CFG`. To call it from any folder, link it once: `ln -s "$PWD/rvw" ~/.local/bin/rvw` (without the link, run
`./rvw <command>` from this folder). The scripts behind the commands (`review`, `post`, `usage`, ...) can also be run directly.

## Running it manually

```bash
cd path/to/ai-review
export REPO_CFG=myrepo
```

### 1. See the queue

```bash
rvw prs -p
```
```
#2041  NEW      2026-03-12 09:30  @alice   [API][PROJ-101] Add retry to the payment client
#2017  UPDATED  2026-03-09 14:05  @bob     [API][PROJ-97] Validate webhook signatures
```

The PR number is a link to the PR on GitHub (Cmd-click; needs a terminal with hyperlink support such as iTerm2 or a
recent Terminal.app, and it is plain text when piped). It takes a few seconds: one GraphQL call fetches every candidate PR together with your reviews and comments (up to 100 per search). Without `-p`
the output is machine format: `<pr> <sha> <NEW|UPDATED> <baseline-sha|-> <author> <opened-at> <title>`.

### 2. Review one PR

```bash
VERBOSE=1 rvw review <pr>                    # commit = current PR head; NEW/UPDATED worked out for you
VERBOSE=1 rvw review <pr> <sha>              # a specific commit (may be shortened)
VERBOSE=1 rvw review <pr> <sha> <base>       # force the baseline; base = `-` for a full review
```

The first line it prints says what it decided, for example `#2017 commit 4b1e90cd: UPDATED since 91a3c07e`. If the
current head is already handled, a manual run still does a full review (`list-prs` would have skipped that PR).

`VERBOSE=1` shows every AI step live, with sub-agent steps indented under their parent. Without it the output only goes to
the log. A review can take up to `TIMEOUT` (60 minutes by default). The result is written to
`data/out/<repo>/<pr>/<sha8>.json` (`sha8` = first 8 characters of the commit). Inspect it before posting:

```bash
jq -r .report data/out/myrepo/<pr>/<sha8>.json
jq '.findings[] | {path,line,confidence,body}' data/out/myrepo/<pr>/<sha8>.json
```

If it fails, read `data/out/myrepo/<pr>/<sha8>.log`.

### 3. Post the result

```bash
rvw post -n -e draft <pr>              # dry run: prints the mode, the findings and the body, posts nothing
rvw post -e draft <pr>                 # pending review, only you can see it until you Submit (safest first try)
rvw post <pr>                          # default: one plain PR comment, sent immediately
rvw post -e comment <pr>               # submitted at once as a Comment review (also: approve, request-changes)
rvw post -e auto <pr>                  # approve if every auto condition holds, otherwise a Comment review
rvw post -e draft <pr> <sha>           # a specific result instead of the latest one
rvw posted 4                           # the last 4 posts
```
```
2026-03-12 17:27  myrepo  #2041  4b1e90cd  draft    0 findings  https://github.com/acme/webshop/pull/2041
2026-03-12 16:41  myrepo  #2056  a91c33e0  draft    2 findings  https://github.com/acme/webshop/pull/2056
2026-03-12 14:30  myrepo  #2051  e44d9b60  draft    1 findings  https://github.com/acme/webshop/pull/2051
2026-03-12 13:51  myrepo  #2041  91a3c07e  approve  0 findings  https://github.com/acme/webshop/pull/2041
```

`sha` is optional everywhere: it defaults to the latest review result of that PR. See [Post modes](#post-modes) for all
modes. With `draft`, open the PR, check "Pending review", then **Submit** or **Discard**.

### 4. Submit or discard a draft

```bash
rvw drafts                             # your pending drafts: <pr> <created> <url> <title>, tab separated
rvw submit -n <pr> auto                # dry run: only prints what auto would pick
rvw submit <pr> auto                   # approve if every auto condition holds, otherwise comment
rvw submit <pr> comment                # or approve, request-changes
rvw submit <pr> discard                # delete the draft
```
```
2056    2026-03-12T16:41:00Z    https://github.com/acme/webshop/pull/2056    [API][PROJ-118] Idempotency
2051    2026-03-12T14:30:00Z    https://github.com/acme/webshop/pull/2051    [WEB][PROJ-115] Lazy images
```

A submit keeps the draft's inline comments and is recorded in `posted.jsonl` like any other post.

### 5. Everything at once

Only after steps 1-4 look right:

```bash
MAX_PR=1 rvw inbox                         # only the newest PR, posted as a draft
POST_EVENT=auto MAX_PR=1 rvw inbox         # same, but approve/comment automatically
rvw inbox                                  # every repo in repos/*.env, up to MAX_PR each
REPO_CFG=myrepo rvw inbox                  # one repo
```

`rvw-inbox` reviews one PR at a time, retrying up to `MAX_TRIES` before moving to the next, and stops after two PRs in a
row fail (probably the AI gateway is down). `POST_EVENT` is the `post` mode it uses; the default is `draft`, so an
unattended run never publishes anything unless you ask.

### 6. Token use and options

```bash
rvw usage                              # tokens per review, a total and an average
CODEGRAPH=on rvw review <pr>           # force a CodeGraph index for this run (off to skip it)
TIMEOUT=900 rvw review <pr>            # any config value can be overridden for one run
rvw help                               # list the commands
rvw                                    # no command: open the TUI
```
```
WHEN        REPO   PR       COMMIT    AGENTS     INPUT    OUTPUT CACHE-READ   EST-USD     CG
03-12 16:38 myrepo #2041    4b1e90cd       6     1.08M    228.8K     15.14M     12.40   on:9
03-12 16:38 myrepo #2041    91a3c07e       6    611.9K    120.4K      8.57M      7.10   on:9
03-12 16:38 myrepo #2017    e7a9b3f0       4    355.1K     60.3K      4.97M      4.30      -
TOTAL              3 runs                 16     2.05M    409.5K     28.68M     23.80
average per review: input 682.0K, output 136.5K, cache-read 9.56M, est. 7.93 USD
```
`EST-USD` is only an estimate (see [Token use](#token-use)).

## Post modes

`rvw post [-n] [-e MODE] <pr> [sha]` (`-n` is a dry run: it prints the mode, findings and the start of the body, and posts nothing). Every post is appended to `data/out/<repo>/posted.jsonl`; `rvw posted [n]` shows the latest
`n` (default 20): time, repo, PR, commit, mode actually used (so `auto` shows `approve` or `comment`), findings, URL.

| `-e` | On GitHub | Draft stage | Listed in Reviewers | Findings |
|---|---|---|---|---|
| `plain` (default) | One ordinary comment in the Conversation tab | no, sent immediately | no | permalinks to `path:line` at the reviewed commit, plus a "reviewed on commit" footer |
| `draft` | Pending review, visible only to you until you Submit or Discard | yes | no, until submitted | inline on code lines |
| `comment` | Review submitted as Comment | no | yes | inline on code lines |
| `approve` | Review submitted as Approve | no | yes | inline on code lines |
| `request-changes` | Review submitted as Request changes | no | yes | inline on code lines |
| `auto` | `approve` when all [auto conditions](#auto-approve-conditions) hold, otherwise `comment` (never `plain`, never `request-changes`) | no | yes | inline on code lines |

- **One pending review per user per PR.** While a draft is open, the review modes cannot be used on that PR and
  `list-prs` skips it. Submit or Discard the draft first.
- **Inline comments only on lines in the diff.** GitHub rejects a whole review if any inline comment points at a line
  outside the PR diff. In the review modes `post` reads the PR diff (`diff-lines`): findings on lines in the diff become
  inline comments, the rest are appended to the review body as permalinks (a note is printed). If the diff cannot be read,
  everything goes to the body. `plain` is not affected.
- **Severity labels.** The AI gives every finding a severity (`blocker`, `major` or `minor`); `post` puts it in front of the
  comment as a bold label (`**Major:** ...`). A result without the field is posted as it is.
- **Inline marks in the body.** In the review modes each bullet of the report's Findings list that is also an inline
  comment gets a ` 💬 inline` mark (matched by its `` `path:line` `` location), and a note under
  the Findings heading says how many of the report's findings are marked on their code lines; the others are only in the body. A finding outside the PR diff cannot be an
  inline comment, so it stays in the report like every other finding.
- **Replies to old threads** are only sent for threads that `fetch-context` saved for that commit (`<sha8>.threads.json`) and
  that the AI marked as fixed with evidence; an unknown thread id is ignored, so it can never abort a post. A failed reply is a
  warning, not an error.
- **A failed submit leaves nothing behind.** If the review was created but could not be submitted, the pending review is deleted
  and `post` exits with an error.
- **Empty sections are dropped.** The prompt tells the AI to omit report sections with no content, and `post` removes any
  `###` section that is empty (typically **Suggestions**) in every mode, so a header never appears alone.
- **Plain comments have no threads**, so the automatic replies to old threads are only sent in the review modes.

### Auto-approve conditions

`-e auto` approves only when **all** of these are true, and posts a `comment` review otherwise (the reason is printed to
stderr, for example `CI is not green: Build (failure), so comment`):

1. The report header is `## Verdict: ✅` (ready to merge). Any other verdict (🟡 ready to merge after..., needs fixes, ❌),
   or a missing/odd header, means `comment`.
2. The PR head is still the reviewed commit (no new pushes since the review).
3. GitHub reports the PR as `MERGEABLE` (no conflicts; `UNKNOWN` counts as not mergeable).
4. Unless `AUTO_REQUIRED_CHECK_PIPELINE_STATUS=false` (then CI is not looked at; default `true`, also when empty), there is at least one check
   and every check is `SUCCESS`, `NEUTRAL` or `SKIPPED` (pending, failed or cancelled means not green, and the message names the check).

The verdict is still the AI's judgement. `auto` approves in your name without you looking, so use it only once draft
results have proven reliable.

## Re-reviews and the baseline

A plain comment is not a GitHub review, so GitHub itself does not remember it. The tool does. The baseline for `UPDATED`
is the first of these that exists:

1. The last non-draft entry in `posted.jsonl` (what this tool posted).
2. The commit of your last submitted review.
3. Your last plain comment on the PR, including ones you wrote by hand. A comment has no commit, so the baseline is the
   last PR commit committed before the comment (if there is none, the whole PR counts as new since the base branch).
   Commit times change after a rebase, so this one is an estimate.

If your latest comment or review is already at the current head, `list-prs` skips the PR. Otherwise it comes back as
`UPDATED` with the diff since the baseline. This also applies after you approved: a new commit brings the PR back and the
AI reviews what changed since the commit you approved. There is no debounce, so every new commit triggers a review. For `UPDATED`, `fetch-context` saves your unresolved review threads, the diff,
and the text of your last review or plain comment (`<sha8>.threads.json`, `.delta.diff`, `.previous.md`). The AI judges each
thread (`post` replies `**Fixed:** …` under the fixed ones). Every thread that is partial or open, and every earlier point without a thread that is still open, comes back as a
`**Masih open:**` finding (`post` does not make a second inline comment of one that repeats an open thread); an open earlier Suggestion stays a suggestion; an earlier point without a thread that is fixed becomes a `**Fixed:**` bullet in Verified.

The diff since the baseline can be far larger than the PR itself: after a rebase or force-push the old commit is no longer
an ancestor of the head (or it is gone), and when the base branch is merged into the PR branch the comparison also contains
other people's changes. `fetch-context` then uses the full PR diff against the base branch instead (a marker file
`<sha8>.rebased` is written and the prompt says so). It also does this when the diff since the baseline is larger than
`MAX_DELTA_KB` and the full PR diff is smaller. Example: a PR whose diff since the last review was 6.7 MB, while the whole
PR was 578 KB.

## Scheduled runs

`rvw schedule` runs `rvw-inbox` on a timer, so reviews start without you. One timer per name, and the settings are arguments, not
a repo file:

```
rvw schedule on  --repo A --every 10                              # repos/A.env, every 10 minutes
rvw schedule on  --repo B --every 30 --mode comment
rvw schedule on  --all --except A,B --every 60 --max 3 --parallel 2   # every other repo in repos/, each in its own process
rvw schedule pause  --repo A                                      # keeps its settings, does not run (resume starts it again)
rvw schedule off [--repo NAME | --all]                            # no argument: every timer of this tool
rvw schedule status                                               # one row per timer (`list` is the tab separated form)
```

| Option | Default | |
|---|---|---|
| `--repo NAME` / `--all` | required | A repo in `repos/`, or every repo except `--except A,B` |
| `--every` | `SCHEDULE_MIN` (15) | 1-59 minutes, or whole hours (60, 120, ... 1380) |
| `--mode` | `SCHEDULE_EVENT` (`draft`) | `draft`, `comment`, `approve`, `request-changes` or `auto` |
| `--max` | `SCHEDULE_MAX_PR` (2) | PRs per repo per run |
| `--parallel` | `MAX_PARALLEL` (3) | Reviews at the same time in one run |

- **Where it lives.** macOS gets one LaunchAgent per timer (`~/Library/LaunchAgents/local.ai-review.inbox.<name>.plist`): it runs in
  your login session, so `gh` can read its token from the keychain. Cron cannot, and `gh` answers `HTTP 401`. Linux gets one crontab
  line per timer, ending with `# ai-review inbox:<name>`. The timer carries its own `PATH` (the folders of `gh`, `jq`, `git` and
  `CLAUDE_BIN`), because both start with an almost empty one. All timers write to one log, `data/schedule.log`.
- **Overlap.** A run still going when the next tick comes makes that tick skip (the lock in `rvw-inbox`); a PR that is being
  reviewed elsewhere is skipped without counting a failure. A Mac that sleeps misses ticks and the next one catches up.
- **`--except` is a fixed list.** A repo you leave out of `all` and whose own timer you remove or pause is reviewed by nothing;
  `status` warns about it. The timer of an older version (no name) shows as `(older)` and any `on` replaces it.
- **In the TUI** the tab **Schedule** (`4` or `s`) lists the timers, `n` creates one and `enter` pauses, edits or deletes it. It calls
  the same commands, so both always agree.
- **Unattended.** The default is `draft`: nothing reaches other people until you submit it. `comment`, `approve`,
  `request-changes` and `auto` are posted with nobody reading them first, and `auto` and `approve` approve in your name.

## Safety

- **The AI is read-only on GitHub.** `review` starts it with a `PreToolUse` hook (`guard-gh`) that rejects any `gh` command
  that would write: `gh api` with a write method, with `-f/-F/--field/--input` outside GraphQL queries, or a GraphQL
  `mutation`, and `gh pr|issue comment|review|merge|close|edit|...`. Only `post` writes. If the AI tries, it receives
  `blocked: review may only read GitHub` and the call does not run. The guard works on the command text, so it is a strong
  safety net rather than a sandbox: the AI still has `Write` access to the filesystem.
- **The legacy reference is read-only.** If `REFERENCE_DIR` is set, the AI may read it (`--add-dir`) through
  `git -C <dir> show|log|grep|ls-tree|cat-file|fetch` on `origin/$REFERENCE_BRANCH`. `guard-gh` rejects every other git
  command there, redirection into it, and any `Write` or `Edit` under it.
- **Isolation.** The review runs in a temporary git worktree, never in your working checkout. Local ignored files are
  copied only if listed in `LOCAL_INCLUDE` (never include `.env` files).
- **Drafts first.** `post -e draft` and `rvw-inbox` (default) stop at a pending review that only you can see. A timer from `rvw schedule` posts as `draft` too, unless you give it another `--mode`.

## Interactive TUI (optional)

`rvw` is a one-screen TUI built on [fzf](https://github.com/junegunn/fzf) (`brew install fzf`, 0.60 or newer), styled
after k9s: shortcuts on top, the search box under them, the PR queue below, and on the right the report of the selected PR
(or the live output of a running job).

```bash
REPO_CFG=myrepo rvw    # without REPO_CFG it asks which repo (rvw with no command opens the TUI)
```

It takes over the whole screen (alternate screen, like vim or k9s) and restores your terminal when you quit, even if
`FZF_DEFAULT_OPTS` sets `--height`. It opens immediately from the last cached queue (`data/queue-<repo>.tsv`) and refreshes
the queue in the background (a few seconds). Keys, in command mode:

| Key | Action |
|---|---|
| `r` | Review the selected PR, as a **background job** |
| `d` | Post the result as a draft, as a background job. Refuses with a short message when the PR has no review result, the result is outdated against the PR head, or it was already posted |
| `i` | Run `rvw-inbox` for this repo as a background job, through a small form with three dropdowns: how results are posted (draft, comment, approve, request-changes or auto; starts at the configured `POST_EVENT`), the maximum number of PRs (starts at `MAX_PR`) and how many reviews run at the same time (starts at `MAX_PARALLEL`; `1` = one after the other), then Start or Cancel. `enter` opens a dropdown or presses a button, `←`/`→` change the value without opening it, `esc` closes a dropdown, `q` cancels. It is drawn on its own screen, so nothing is left in the terminal history |
| `v` | Toggle the job log in the preview for every PR (the panel title then reads `JOB LOG`; `v` again returns to the reports). It is per session: it is cleared when the TUI starts. The log view follows the newest line, so there is nothing below to scroll to until you press `K` |
| `1` `2` `3` `4` | Jump to the tab **Queue**, **Drafts**, **History** or **Schedule** (see below) |
| `tab` / `shift-tab` | Next / previous tab |
| `←` / `→` | Previous / next tab (while the search box is open they move the text cursor instead) |
| `esc` | Back to the Queue tab (when the search box is open, the first `esc` only closes it) |
| `m` | Pick the model and the plugins of the next reviews **of the focused PR**, from `MODELS` (`default` = the all-PRs choice, else the config) and the plugins of `$CLAUDE_CONFIG_DIR/settings.json` (enter flips one on/off). Kept in `data/jobs/<repo>/pr/<pr>/` until you change it. Used by reviews started from `rvw` on that PR |
| `M` | The same for every PR and for inbox runs started from this screen (`data/jobs/<repo>/model` and `plugins`); a PR's own choice wins, per plugin |
| `c` | Delete the local data (results, state, job logs) of merged PRs, after a yes/no box whose preview lists them (`rvw clear`). The posting history stays |
| `p` | Jump to Drafts: PRs where you drafted a review that still waits for Submit (pressed again, back to the Queue) |
| `s` | Jump to Schedule, the list of timers (pressed again, back to the Queue) |
| `n` | New timer: opens the form on the Schedule tab (see below) |
| `x` | Cancel the job on the PR under the cursor (else the inbox run, or the only job that runs) |
| `enter` | Action screen for the PR (see below) |
| `o` | Open the PR in the browser |
| `/` | Search the queue (esc returns to command mode) |
| `l` | Make the preview wide (press again to restore) |
| `J` / `K` | Scroll the preview |
| `R` (or `ctrl-r`) | Reload the queue (or the drafts list while it is shown) |
| `h` | Jump to History (pressed again, back to the Queue) |
| `ctrl-/` | Hide or show the preview |
| `q` | Quit |

**Tabs.** The top border of the list box is a tab bar with a count per tab. The active tab is a coloured pill (cyan Queue,
yellow Drafts, grey History, green Schedule), the others are dim; a Drafts count above zero is highlighted. The Drafts count shows `·` until
that tab has been opened once, because it needs a GitHub query. Digits are ordinary characters while the search box is open, so
you can type a PR number there. An empty tab says so in the preview (for example "No pending drafts."), and every mode of `rvw`
tolerates missing arguments. The selected row is an amber highlight band; the list has no pointer character.

**Schedule tab.** The timers of `rvw schedule`, for every repo (one row each: name, active or paused, every, mode, max PRs,
parallel reviews, and the repos an `all` timer leaves out). The preview shows what the timer runs, the warnings of `rvw schedule status` and the
end of `data/schedule.log`. `n` opens a form (run for a repo or `all`, every, post mode, max PRs, parallel; `Except` of an `all` timer is
filled with the repos that have a timer of their own); `enter` on a row opens a menu: **Pause** or **Resume**, **Edit settings**
(a paused timer stays paused) and **Delete** (asks first). The tab only manages timers: it runs nothing itself, and `r`/`d` say so.
`auto` and `approve` are shown in red in the list and warned about in the form. It calls the same `rvw schedule` commands you can
type, so the two always agree.

**Posting history (`h`, tab 3).** Every post this tool made for the repo, grouped per PR (the PR with the newest post first).
Each PR has a parent row (`#2041  @author  4 reviews`) and one child row per post, newest first, with the date only on the child:

```
#2041  @carol-dev          3 reviews                  in 2.2M out 447.9K    31m12s
  ├─ draft            4b1e90cd  0 findings  in 1.08M out 228.8K   14m05s  03-12 17:27
  ├─ draft → approve  91a3c07e  0 findings  in 611.9K out 120.4K  9m40s   03-12 13:51
  └─ comment          c02f7d15  2 findings  in 502.3K out 98.7K   7m27s   03-12 09:10
#2017  @dave               1 review
  └─ approve          e7a9b3f0  0 findings  in 355.1K out 60.3K   5m03s   03-11 15:18
```

Each child also shows the tokens that review used (`in 1.08M out 228.8K`, input and output of all sub-agents together, from the
`<sha8>.usage.json` saved by `review`; blank when a review has none) and how long the review ran (`14m05s`, from its start to the
saved result; a review from before this was recorded takes it from the times of its files, and stays blank when it has none), and a PR
with several reviews shows both totals on the parent row. The author is the PR's author on GitHub: `posted.jsonl` does not store it, so opening the History tab (and `R` there) fetches the missing
ones in one GraphQL call and keeps them in `data/out/<repo>/authors.tsv`; a PR that GitHub cannot find shows no author. `rvw usage` gives the full table. The event is colour-coded. A draft that you later submitted at the same commit is one review, shown as `draft → approve`
(or `comment`, `request-changes`) and dated at the submit; a draft never submitted stays `draft`, and a plain comment never
counts as submitting a draft. The count of the tab is still the number of posts, while the parent rows count reviews. The preview follows the row: on a child it shows the review report of **that commit** and marks the posts
made with it, on a parent the latest report. `/` filters by PR number, `enter` or `o` opens the PR, `h` again returns to the
queue. `p` and `h` replace each other. The CLI equivalent, across all repos, is `rvw posted [n]`.

**Pending drafts (`p`, tab 2).** A PR with a pending draft of yours is skipped by the queue on purpose, so it can disappear until the
draft is submitted or discarded. `p` swaps the list for those PRs (`✎ #123 draft since ...`, one GitHub query via `list-drafts`: open PRs that are
review-requested to you, that you reviewed, or that this tool drafted, keeping those where you have a pending review, so a draft
made by hand or by an interrupted run is listed too); `R` refreshes the list and its count, `o` opens the PR in the browser, and `p` again returns to the queue. It only knows about
drafts that this tool recorded.

`enter` on a draft opens a menu: **Submit as Auto**, **Comment**, **Approve**, **Request changes**, **Discard**, or open in the
browser. A submit keeps the draft's inline comments and asks for confirmation first (the right side shows what will happen).
Auto picks the event from the verdict exactly like `post -e auto`: approve only if the verdict is ✅, the PR is still at the
reviewed commit, it is mergeable and CI is green; otherwise comment. The same actions exist on the command line:
`rvw submit [-n] <pr> auto|comment|approve|request-changes|discard` (`-n` only prints what auto would pick).

**The queue follows your posts.** A PR disappears from the Queue as soon as a post records it as handled at its current commit,
also while a long inbox is still running (the list is not reloaded from GitHub until the job ends, so this is applied to the
cached list). If the author pushes a new commit, the PR comes back as `UPDATED`.

**Inbox run table.** While an inbox is running, the preview of every PR starts with a table of that run:

```
Inbox run  1/4 done · 1 running · 2 waiting · started 14:02
  ✓ #2001   NEW      draft · 2 findings · 4m12s
  ⟳ #2002   UPDATED  reviewing… · started 14:07
  · #2003            waiting
  · #2004            waiting
```

For the PR being reviewed, and in the job log view (`v`), the table is a fixed header and the job log streams under it: it follows the newest line,
and `K`/`J` scroll it (the header stays; scrolling up stops the following until you scroll back down). The table is reloaded by itself when a PR
starts or ends, which restarts the log view at its end. After the run ends the table stays in the `v` view, marked finished or stopped. Other jobs (a single
review or post) keep the plain `tail -f` stream.

`rvw-inbox` announces the PRs it will take (`plan (4): #2001 #2002 ...`) and writes `#N took Ns` after each one; the table is read from that
log. A PR is `✓` (posted, with the mode and the number of findings), `⟳` reviewing (`↻` on a retry), `·` waiting, `✗` skipped after failing,
The title line shows when the run started and each `⟳` row when that review began (`review` writes `<sha8>.started` next to the result). `⊘` being reviewed elsewhere, or `–` not run (the run stopped after two failures in a row). Logs of runs made before this existed have no plan, so
their table only lists the PRs that were started.

**Running marker.** The PR whose review or post is running has a yellow `⟳` in front of its row in the queue (the other rows
stay aligned). For the inbox it is the PR being reviewed right now, read from the inbox log, and it moves on to the next PR as
the inbox does; with the cursor on that PR the preview shows the live log, on other PRs it shows their reports; it appears within a second of starting the job and disappears when the job ends. The title shows the elapsed
time, and its `⟳` is a spinner that turns about five times a second (fzf cannot animate the list or the preview without reloading them, so the rows
keep a still `⟳`). The marker is drawn from the cached queue, so it needs no network call.

**Ready marker.** A green `●` in front of a row means the PR has a review result for its current head that was not posted yet (a
draft counts as posted). Press `d` or enter on it. A result of an older commit gets no mark. It follows the job ending, and goes
away once you post.

**Messages are modals.** When a key cannot do what you asked, a box sized to its message appears in the middle of the screen,
with the level (Info, Warning, Error) in its border, the reason and what to do next (the title also shows a short note for a few seconds). Press `enter`, `esc` or `q` to close it.
It covers: `d` without a review result, with an outdated result, or for a result that was already posted; `r`, `d` or `i`
while another job is running; and `x` when no job is running. Keys that can proceed run without any screen flicker.

**A failed job explains itself.** When a job you saw running ends with an error (not done, not cancelled), an Error box appears once:
what happened (timeout, the AI wrote no valid result, the AI gateway refused or did not answer, or the exit code), the last lines
of the log, and two buttons: **Show log** (opens the job log view) and **Close**. It appears only for a job that was running
while the TUI was open, so old failures do not pop up when you start it.

**Posting while another job runs.** A post is short, so `d` and the action screen post an existing result of a PR while any job
is running: it runs in the foreground and the outcome appears in a box (Info with the result line, or Error with the message).
A PR that a running job is working on is refused. Starting a review needs a free slot (see below), so when all slots are taken the
action screen offers no "Review". This is what makes the inbox
usable: PR 1 can be posted while PR 2 is still being reviewed.

**Jobs never close the TUI.** `review`, `post` and the inbox run detached. Up to `MAX_PARALLEL` run at once (reviews of different PRs, plus the inbox), each
with its own live log; `r` on a PR that already has a job, or when all slots are taken, is refused. While jobs run, the title
shows `⟳ review #123 03:21 · ⟳ review #124 01:05` and the preview of each PR streams its live output like `tail -f`, always on the newest line.
Scroll up with `K` to read earlier output; the view then stays where you put it and does not jump (move the cursor away
and back to follow again); when it ends the title shows `✓ ... done` or
`✗ ... failed` for two minutes. A job keeps running if you quit the TUI. Its files are in `data/jobs/<repo>/`.
An `rvw-inbox` you start from a terminal is not a TUI job and does not show up there (its results appear in the reports
once finished; `VERBOSE=1 rvw inbox` streams it in that terminal).

**Action screen (`enter`).** A full-screen view with the PR title, author, status and baseline, a list of actions and a
preview of what each action will do. For the post actions the preview is the real dry run (`post -n`): the mode, how many
findings go inline or into the body, and the start of the body; for `auto` it shows whether it would approve or comment.
The preview shows the body **exactly as it will be posted** (the cleaned report plus the findings, built once and used for
both the dry run and the real post) and, for review modes, the inline comments on code lines; scroll it with `J`/`K`. The
main preview shows the same cleaned report and how many findings will be added to it.
Plain and auto, which publish immediately, ask for confirmation on a second full-screen view. Draft is a single key (`d`)
because only you can see it.

It has no state of its own besides the queue cache and the job files, and only calls `list-prs`, `review`, `post` and
`posted`, so it works the same for any repo in `repos/`. The only GitHub-specific line is "open in browser". On terminals
narrower than about 100 columns the preview moves below the list.

## Token use

```bash
REPO_CFG=myrepo rvw usage        # one row per review (all repos without REPO_CFG), then a total and an average
```

Columns: when, repo, PR, commit, number of sub-agents, input, output and cache-read tokens (all agents together), and an estimated
cost. The numbers come from the last `result` event of the AI's stream log. Only runs with `VERBOSE=1` (the TUI always does) keep
that log. `review` saves a small `<sha8>.usage.json` next to the result, so the numbers stay after the raw log is deleted
(`LOG_DAYS`); older runs are read from their log while it exists. The last column, `CG`, shows `on:N` for a review that had a CodeGraph index, N being how many times the AI actually called it (0 means it was available but never used), and `-` otherwise: compare two reviews of the same PR, `CODEGRAPH=off rvw review <pr>` then `CODEGRAPH=on rvw review <pr>`, noting the numbers after the first run because the second one overwrites its log. Most of the volume is cache-read tokens (the context re-read on
every turn); input and output are what is billed at the full rate by most providers. The dollar figure is the AI CLI's own
estimate: with a model name it cannot price (a gateway alias, reported as `costBasis: unknown`) it is only a rough guide, not a bill.

## Configuration

Precedence: **environment at run time** > `repos/<name>.env` > `config.env`. Example: `MAX_PR=2 TIMEOUT=600 rvw inbox`.

| Variable | Default | Meaning |
|---|---|---|
| `CLAUDE_BIN` | `claude` | AI CLI to run |
| `TIMEOUT` | `3600` | Max seconds for one review before the AI is killed |
| `MODELS` | empty | Models a review may use, space separated, named exactly as the gateway serves them (a gateway can namespace them, for example `vendor/model`). `rvw` offers them with `m` |
| `MODEL` | empty | The model of the review, one of `MODELS`: it sets `ANTHROPIC_MODEL`, the small model and the four `ANTHROPIC_DEFAULT_*_MODEL` aliases, so subagents follow. Empty = what `CLAUDE_BIN` picks. A name not in `MODELS` is refused (exit 64). The wrapper must not hard-code those variables |
| `PLUGINS_OFF` | empty | Plugins the review does not load, comma separated `name@marketplace` (`rvw`: `m` turns them off/on). Passed to the AI as `enabledPlugins: false` in `--settings`, so it wins over your own config. Empty = your config decides |
| `PLUGINS_ON` | empty | Plugins the review loads although your config has them off, same form as `PLUGINS_OFF` (`rvw`: `m`). A plugin in both lists stays off |
| `DONE_GRACE` | `120` | Seconds the AI may keep running after it wrote a valid result (for example a hung background agent), then it is stopped and the review goes on |
| `MAX_TRIES` | `2` | Review attempts per PR before moving on to the next PR |
| `RETRY_WAIT` | `60` | Seconds to wait between attempts |
| `MAX_FAILS` | `2` | A PR that fails this many times at the same commit is skipped until a new commit |
| `MAX_PR` | `5` | Max PRs per run per repo |
| `SCHEDULE_MIN` | `15` | `rvw schedule on --every` default: minutes between timed runs (1-59, or whole hours: 60, 120, ... 1380) |
| `SCHEDULE_MAX_PR` | `2` | `rvw schedule on --max` default: max PRs per repo per timed run |
| `SCHEDULE_EVENT` | `draft` | `rvw schedule on --mode` default: how a timed run posts (`draft`, `comment`, `approve`, `request-changes`, `auto`). Anything but `draft` reaches other people with nobody watching; `auto` approves in your name. The timer keeps the value it was installed with: run `rvw schedule on` again after changing it |
| `MAX_PARALLEL` | `3` | Reviews of different PRs run at the same time in `rvw inbox`; `1` = one after the other. Each PR has its own worktree and lock. Mind the AI rate limits and memory |
| `MIN_CONF` | `90` | Only findings with confidence >= this are posted |
| `TEMPLATE` | `templates/pr-review-01.md` | Report format, relative to the tool folder |
| `TEAM_AUTHORS` | per repo | GitHub logins (lowercase) whose PRs are reviewed; empty means all authors |
| `INBOX_KEEP_AWAKE` | `true` | `true` (or empty): `rvw-inbox` keeps the Mac from sleeping while it runs (macOS `caffeinate -i`, ends with the run; closing the lid still sleeps it). `false`: do not |
| `OPENED_SINCE` | empty | Do not queue PRs opened before this date: `YYYY-MM-DD`, or `Nd` for the last N days. For a repo you joined later; set it per repo. An unreadable value stops `list-prs` instead of queueing everything |
| `INCLUDE_UNREQUESTED` | `0` | `1`: also queue the open PRs of every `TEAM_AUTHORS` login when nobody requested your review, for repos where review is not always requested. Needs `TEAM_AUTHORS`; costs one extra GitHub search per author. `MAX_PR` still caps what `rvw inbox` takes |
| `AUTO_REQUIRED_CHECK_PIPELINE_STATUS` | `true` | `true` (or empty): `auto` and `submit auto` approve only when CI passed. `false`: CI status is not looked at, for repos where CI does not gate the merge. The verdict, the reviewed commit and `MERGEABLE` are still required |
| `REVIEW_SKILL` | per repo | Skill name, or a skill folder path relative to `TARGET` |
| `LOCAL_INCLUDE` | per repo | Git-ignored local files copied into the review worktree |
| `VERBOSE` | `0` | `1` shows the AI steps live |
| `MAX_DELTA_KB` | `500` | Re-review: if the diff since your last review is larger than this and the full PR diff is smaller, the full PR diff is used instead (see Re-reviews) |
| `LOG_DAYS` | `14` | `rvw-inbox` deletes raw `.log` files older than this (they reach tens of MB); `.json` results stay |
| `CODEGRAPH` | `off` | `off`, `on` or `auto`: build a CodeGraph index in the review worktree (`codegraph init`, about 20 s and 140 MB for a large repo) and tell the AI to query it instead of reading files one by one. `auto` does it only when the PR changes at least `CODEGRAPH_MIN_FILES` files. Needs the `codegraph` CLI; if the index cannot be built the review runs without it |
| `CODEGRAPH_MIN_FILES` | `15` | Threshold for `CODEGRAPH=auto` (the changed-file count comes from GitHub) |
| `POST_EVENT` | `draft` | `post` mode used by `rvw-inbox` (set it in the environment) |
| `REFERENCE_DIR` | per repo | Optional read-only checkout of the legacy implementation a rewrite is compared with (see Safety) |
| `REFERENCE_BRANCH` | per repo | Remote branch of that checkout the AI reads (`origin/<branch>`, never the local checkout) |

To add a repo: `cp repos/_example.env.example repos/<name>.env`, set `TARGET` (and optionally the skill, team, and local
files), then run `REPO_CFG=<name> rvw review <pr>` once before including it in `rvw-inbox`.

## Troubleshooting

| Symptom | Cause / action |
|---|---|
| `no valid JSON result` | The AI did not write a result (asked a question, errored, or timed out). Read `data/out/<repo>/<pr>/<sha8>.log` |
| `blocked: review may only read (...)` | The guard stopped a write attempt by the AI. Once or twice is normal; the review continues |
| PR missing from `list-prs` | Nobody requested your review and `INCLUDE_UNREQUESTED` is `0`, handled at that commit (`data/state/<repo>/<pr>`, or your latest comment/review is at the head), author not in `TEAM_AUTHORS`, opened before `OPENED_SINCE`, you have a pending review on it, or it is a draft PR |
| PR is `NEW` but you already commented | Only reviews, comments, and posts under your login count. Check with `gh api repos/OWNER/REPO/issues/<pr>/comments` |
| Inline comments missing, findings in the body | The finding's line is outside the PR diff. A note on stderr says how many when it happens |
| Cannot discard a pending review in the UI | Delete it via the API: `gh api -X DELETE repos/OWNER/REPO/pulls/<pr>/reviews/<review-id>` (find the id with `gh api repos/OWNER/REPO/pulls/<pr>/reviews`) |
| The REST API shows 0 comments for a pending review | Pending inline comments are not listed by REST. Use GraphQL (`reviews(states: PENDING)`) or look in the UI |
| `auto` posted a comment, not an approve | See the reason printed on stderr: verdict not ✅, new commit, conflict, or CI not green |
| `syntax error near unexpected token` at the end of a review | A script was edited while it was running (bash reads a script as it executes). Do not edit the scripts during a run. The AI result written before the error is still valid; check it with `jq -e . data/out/<repo>/<pr>/<sha8>.json` |
| `skipped: failed 2 times at this commit` | `rm data/state/<repo>/<pr>.fails` to force, or wait for a new commit |
| `the PR head is X, ... not posted` (exit 76) | `post`, `submit-draft` and `review <pr> <sha>` refuse a commit that is no longer the PR head (`post -n` only warns). Review again; `rvw-inbox` skips such a PR without counting a failure |
| `another review of this PR is running, skipping` (exit 75) | The same PR is being reviewed by the TUI, `rvw-inbox` or a manual run (they share one worktree). `rvw-inbox` skips such a PR without counting a failure. A lock left by a crash is taken over after `TIMEOUT` + 15 min, or `rmdir data/locks/<repo>-<pr>` |
| `another run is already in progress, skipping` | If you are sure none is: `rmdir data/.lock` (or `data/.lock-<repo>` for a timer of one repo) |
| A timer does not run, or `data/schedule.log` shows `HTTP 401` or `command not found` | `rvw schedule status` shows what is installed. `401`: the job cannot read your `gh` token (cron on macOS cannot read the keychain; use the LaunchAgent that `rvw schedule on` installs). `command not found`: the tool is not in the timer's `PATH`, run `rvw schedule on` again from a shell where `gh`, `jq`, `git` and `claude` work |
| Scrolling in iTerm moves the terminal scrollbar instead of the preview | iTerm handles the wheel itself and does not pass it to fzf. In the profile (Settings, Profiles, Terminal) turn off "Save lines to scrollback in alternate screen mode" and keep mouse reporting on; open a new tab afterwards. `J`/`K` always scroll the preview |
| Terminal looks broken after killing the TUI | `reset`. The TUI and its forms restore the screen on quit and on `ctrl-c`/`kill`, but a `kill -9` cannot |
| A PR was posted as a draft although the mode was `auto` (or has a draft that is not in `posted.jsonl`) | Older versions created the review first and aborted when a reply to an earlier thread failed, leaving it pending. Now replies go only to threads saved for that commit, a failed reply is a warning, and a failed submit deletes the pending review. An old orphan shows in the Drafts tab: submit or discard it |
| Run stopped after 2 consecutive failures | Probably the AI gateway is down. Try later; the failure counts of those two PRs were rolled back |
| Re-review a PR that was already processed | `rm data/state/<repo>/<pr>`, and delete the old draft on GitHub first |

## Folder contents

```
config.env         global config
repos/<name>.env   per-repo config (+ _example.env.example)
prompt.md          instructions for the AI (edit here to tune the review)
templates/         report format
docs/              screenshots used by this README (dummy data)
rvw-inbox          orchestrator: list-prs -> review -> post, per PR
list-prs           choose PRs
list-drafts        my pending drafts that still wait for Submit (used by the TUI)
review             run the AI (JSON result)
guard-gh           hook that blocks GitHub writes, and any write to the legacy reference, while the AI runs
fetch-context      old threads, comments, and the diff since your last review (for UPDATED)
post               send the result to GitHub (see Post modes)
diff-lines         helper: which lines of a PR diff can take inline comments
clean-report       helper: drops empty report sections (header included) before posting
clear              deletes the local data of merged PRs (`rvw clear -n` lists them first); posted.jsonl stays
rvw                one command for everything: no argument opens the fzf TUI (background jobs, action screen, inbox form, drafts menu), `rvw usage|post|review|...` runs the tools
schedule          `rvw schedule`: timers for rvw-inbox (LaunchAgent on macOS, crontab on Linux)
submit-draft       submit or discard my pending draft of a PR with a chosen event (used by the TUI, also on its own)
posted             list what was posted (reads data/out/<repo>/posted.jsonl)
usage              token use per review and in total (reads the stream logs and the <sha8>.usage.json summaries)
lib.sh             shared configuration and the baseline logic (prbase)
data/              created automatically:
  state/<repo>/<pr>            last processed commit (+ <pr>.fails counters)
  out/<repo>/<pr>/<sha8>.*     .json result, .log raw AI log, .threads.json + .delta.diff + .previous.md (re-reviews)
  out/<repo>/posted.jsonl      one line per post
  jobs/<repo>/                 the running or last TUI job (pid, log, exit)
  locks/<repo>-<pr>/           held while a PR is being reviewed
  queue-<repo>.tsv             cached queue for the TUI
  schedule.tsv, schedule.log   the timers as the TUI lists them, and the log of all timers
  wt/                          temporary worktrees
  .lock
```

## Known issues

- **The scheduler was tested with stubs only.** `launchctl` and `crontab` were faked in the tests, not run for real: try `MAX_PR=1 rvw inbox` once by hand, then `rvw schedule on`, before you rely on it.
- **Multi-agent reviews take longer and cost more.** They share the single `TIMEOUT` (60 minutes by default). To see whether a
  run really used sub-agents: `jq -r 'select(.type=="assistant")|.message.content[]?|select(.type=="tool_use")|.name' data/out/<repo>/<pr>/<sha8>.log | sort | uniq -c`
  and look for `Agent` or `Task`.
- **The AI is not limited to the `--allowedTools` list in practice**: your own Claude permissions also apply, so it may run
  other commands (for example tests) inside the temporary worktree. The `guard-gh` hook still blocks writes to GitHub.
- **The AI does not read the legacy Java unless `REFERENCE_DIR` is set** (set it per repo in `repos/<name>.env`); without it a review can only repeat what the PR says about the old behaviour, and says so under "Not reviewed".
- **The AI cannot build or run tests** unless generated or ignored files it needs are copied via `LOCAL_INCLUDE`; it then
  relies on CI results and says so under "Not reviewed".
- **`list-prs` reads at most 100 PRs per search** (review-requested and reviewed-by), and only your last 100 comments per PR
  are considered when estimating the baseline.
- **A review that hangs is retried from scratch**, not resumed.
- **No debounce**: a PR with many small pushes is reviewed after each one (up to `TIMEOUT` each).
- **Scripts must not be edited while a run is in progress** (see Troubleshooting).
- **Permalinks assume github.com.** GitHub Enterprise hosts need the URL in `post` changed.

## License

[MIT](LICENSE)
