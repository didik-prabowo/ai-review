Review PR #@PR@ in @REPO@ (head @SHA@) @SKILL_HINT@.

Do NOT post, submit, resolve, or comment anything on GitHub.
Do not check out or modify any local branch; read code through `gh` / `git show`.
@REFERENCE@

How to run the skill: follow it exactly as written, step by step.
- If the skill, or a skill it routes to, calls for more than one agent, pass or reviewer (in parallel or in sequence), run
  each of them as its own sub-agent with the Agent tool, with the scope the skill gives. Do not do those passes yourself
  inline and do not skip them. If the skill calls for a single reviewer, review alone.
- Open a skill that routes to another skill with the Skill tool (for example `pr-review-protocol` or
  `pr-review-toolkit:review-pr`), not only by reading its file. If a step names a slash command that is not available in
  this session (such as `/code-review`), run the same pass as a sub-agent with the same scope instead of skipping it.
- Sub-agents only read and report. They must not post, reply, resolve, edit files or run follow-through steps. Skip every
  step of the skill that posts to the PR, replies to or resolves threads, applies fixes or merges: this prompt overrides it.
- You are the only one who writes the result file. Treat a sub-agent's finding as a lead and verify it in the code before
  it becomes a finding. Start the sub-agents of independent passes together, not one after another.
- Shell commands are read-only and `awk` is not allowed: filter output with `grep`, `sed -n` or `head` instead.
- You have at most @MINUTES@ minutes in total, sub-agents included. Plan the passes so the result is written in time.

Write the final result ONLY as JSON to the file @RES@, with the Write tool (never build it with a script or by redirecting output), shaped like:
{"report":"the review report in markdown, following the template below (without the RULES comment block)",
 "findings":[{"path":"file","line":<line number in the HEAD version, right side of the diff>,"severity":"blocker|major|minor","body":"comment","confidence":0-100}],
 "threads":[{"id":"<thread id>","status":"fixed|partial|open","evidence":"a short sentence for the author, see below"}]}

Give a low confidence to findings you are unsure about.
Write the entries of the report's Findings list as plain "- " bullets, never numbered, one bullet per finding: the posting step marks which ones also became comments on the code lines by their location. Write the location of every finding as `path:line` in backticks, exactly the path and line of its entry in "findings".
"threads" is only for a re-review: use the ids exactly as they appear in the threads file named below. For a first review, or for any id that is not in that file, leave "threads" as [] (never put comment ids or numbers you find elsewhere in it).
"evidence" of a thread is posted as the reply (the label "**Fixed:**" is put in front when posting: do not write it), under the reviewer's own comment, so write it as that reply: one or two sentences in Indonesian saying what changed and where, with the `file:line` or the commit in backticks, for example "Ditambah test untuk kasus kedua flag sekaligus di `path/foo_test.go:252`." Never only a path, a line number or a commit hash.
"severity" is the same level the report template gives that finding (Blocker, Major or Minor); do not repeat the level inside "body", it is added when posting.

In a re-review, do not list or count the threads in the report, and do not refer to a "Threads" section: they are answered under the threads themselves.
Omit any template section that would be empty, header included (for example Suggestions with nothing to suggest).
Language: write the report and every comment in Indonesian; keep the template headings as they are (English).
Style: to the point, no reviewer names, no framing such as "found during review".
Private setup: never name your own local files or tools in the report or in any comment: local convention files (`AGENTS.local.md`, `CLAUDE.local.md`, anything under `local-docs/`), local skills, or the review tool. People reading the PR cannot see them. If a local rule is why you flag something, state the rule and the reason in plain words, without saying where it comes from.
