# Shared configuration, sourced by the other scripts. Needs REPO_CFG (a file name in repos/, without .env).
set -eu
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
[ ! -f "$(dirname "${BASH_SOURCE[0]}")/.env" ] || while IFS='=' read -r k v; do case "$k" in ''|\#*|*[!A-Za-z0-9_]*) ;; *) [ -n "${!k+x}" ] || export "$k=$v" ;; esac; done <"$(dirname "${BASH_SOURCE[0]}")/.env"   # git-ignored KEY=value lines (API keys for CLAUDE_BIN, which timers do not inherit); the environment wins

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_CFG="${REPO_CFG:?set REPO_CFG, e.g. REPO_CFG=myrepo}"
[ -f "$DIR/repos/$REPO_CFG.env" ] || { echo "no such repo config: repos/$REPO_CFG.env" >&2; exit 1; }
. "$DIR/repos/$REPO_CFG.env"   # the per-repo file is read first so it wins over the global one
. "$DIR/config.env"

BASE_DIR="$DIR/data"; STATE="$BASE_DIR/state/$REPO_CFG"; OUT="$BASE_DIR/out/$REPO_CFG"
mkdir -p "$STATE" "$OUT"

# Result files per PR: data/out/<repo>/<pr>/<sha8>.{json,log,threads.json,delta.diff}
pfx() { mkdir -p "$OUT/$1"; echo "$OUT/$1/${2:0:8}"; }   # <pr> <sha> -> path prefix

# Failure count per PR at the same commit: data/state/<repo>/<pr>.fails holds "<sha> <count>"
failcount() { local n; n="$(awk -v s="$2" '$1==s{print $2}' "$STATE/$1.fails" 2>/dev/null)"; echo "${n:-0}"; }   # <pr> <sha>
failbump() { echo "$2 $(( $(failcount "$1" "$2") + $3 ))" >"$STATE/$1.fails"; }                                 # <pr> <sha> <+1|-1>

REPO="${REPO:-$(cd "$TARGET" && gh repo view --json nameWithOwner -q .nameWithOwner)}"
ME="${ME:-$(gh api user -q .login)}"

# Baseline "already handled by me" for one PR: its commit sha, or "-" if never handled.
# Order: my last submitted review, overridden by the last post made through the tool (not a draft); if still empty,
# my last plain comment (it has no commit_id: use the last PR commit before that comment, or the parent
# first commit = the whole PR).
prbase() {   # <pr> [commit of my last review, "-" if none] [time of my last comment, "-" if none]
  local pr=$1 base posted at   # optional arguments from list-prs (already fetched in one go); without them they are fetched per PR
  if [ $# -ge 2 ]; then base=$2
  else base="$(gh api --paginate "repos/$REPO/pulls/$pr/reviews" </dev/null | jq -rs --arg me "$ME" 'add|[.[]|select(.user.login==$me)]|last|.commit_id // "-"')"; fi
  posted=""; [ -f "$OUT/posted.jsonl" ] && posted="$(jq -rs --argjson pr "$pr" '[.[]|select(.pr==$pr and .event!="draft")]|last|.sha // empty' "$OUT/posted.jsonl")"
  [ -z "$posted" ] || base="$posted"
  if [ "$base" = "-" ]; then
    if [ $# -ge 3 ]; then at=$3; [ "$at" != "-" ] || at=""
    else at="$(gh api --paginate "repos/$REPO/issues/$pr/comments" </dev/null | jq -rs --arg me "$ME" 'add|map(select(.user.login==$me))|last|.created_at // empty')"; fi
    if [ -n "$at" ]; then
      base="$(gh api --paginate "repos/$REPO/pulls/$pr/commits" </dev/null | jq -rs --arg at "$at" \
        'add as $c | ([$c[]|select(.commit.committer.date <= $at)]|last|.sha) // $c[0].parents[0].sha')"
    fi
  fi
  echo "$base"
}

# auto_event <pr> <sha> <result.json>: sets $event (approve|comment) and $why (empty when approving).
# approve only if the verdict is ✅ AND the PR is still at this commit, mergeable and CI green; otherwise comment.
# A check that did not pass is named in $why. AUTO_REQUIRED_CHECK_PIPELINE_STATUS=false skips the CI test entirely (empty or anything
# else means true). It fails closed: a PR state that cannot be read is a comment.
auto_event() {
  local cireq=1 prj
  case "$(tr A-Z a-z <<<"${AUTO_REQUIRED_CHECK_PIPELINE_STATUS:-true}")" in false|0|no|off) cireq=0 ;; esac
  event=comment; why="verdict is not ✅"
  case "$(jq -r .report "$3" 2>/dev/null | grep -m1 '^## Verdict:')" in "## Verdict: ✅"*)
    if ! prj="$(gh pr view "$1" --repo "$REPO" --json headRefOid,mergeable,statusCheckRollup </dev/null 2>/dev/null)" || ! jq -e . >/dev/null 2>&1 <<<"$prj"; then
      why="could not read the PR state from GitHub"; return 0
    fi
    why="$(jq -r --arg s "$2" --argjson cireq "$cireq" '
      [.statusCheckRollup[] | select(((.conclusion // .state) | IN("SUCCESS","NEUTRAL","SKIPPED")) | not)
         | "\(.name // .context) (\((.conclusion // .state) | ascii_downcase))"] as $bad
      | if .headRefOid != $s then "there is a new commit after the review"
      elif .mergeable != "MERGEABLE" then "merge status is \(.mergeable)"
      elif $cireq == 1 and (.statusCheckRollup|length) == 0 then "the PR has no CI checks"
      elif $cireq == 1 and ($bad|length) > 0 then "CI is not green: " + ($bad | join(", "))
      else "" end' <<<"$prj")" || why="could not evaluate the PR state"
    [ -n "$why" ] || event=approve ;;
  esac
}

# jq program that turns the AI's stream-json log into readable lines (review shows it live; rvw shows it for a PR inside an inbox run)
STREAM_JQ='select(.type=="assistant") | (if .parent_tool_use_id then "   ↳ " else "" end) as $i | .message.content[]
      | if .type=="text" then $i + "💬 " + .text
        elif .type=="tool_use" then $i + "🔧 " + .name + ": " + (((.input.subagent_type // "") + " " + ((.input.description // .input.command // .input.file_path // .input.pattern // (.input|tostring)) | tostring)) | ltrimstr(" ") | .[0:160])
        else empty end'
