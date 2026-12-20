#!/usr/bin/env bash
# session-merge.sh | merge the session PR once it is up to date and green, then leave the repo clean.
# Exit 0: merged and clean (state: Complete).
# Exit 1: blocked or failed; nothing merged (state: Ready, report the blocker).
# Exit 3: gh unavailable; cannot merge from here (state: Ready).
# Optional env: MERGE_METHOD (squash | merge | rebase; default squash), MERGE_WAIT (seconds per wait; default 900).
set -u

here=$(cd "$(dirname "$0")" && pwd)
wait=${MERGE_WAIT:-900}
method=${MERGE_METHOD:-squash}
blocked() { echo "BLOCKED: $1"; echo "State: Ready. Do not bypass protection. Report this blocker."; exit "${2:-1}"; }

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "FAIL: not a git repo"; exit 2; }
command -v gh >/dev/null 2>&1 || blocked "gh is not installed; the PR cannot be merged from here" 3
case "$method" in squash|merge|rebase) ;; *) blocked "MERGE_METHOD must be squash, merge or rebase" ;; esac

default=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')
if [ -z "$default" ]; then
  for b in main master; do
    git show-ref --verify --quiet "refs/heads/$b" && default=$b && break
  done
fi
[ -z "$default" ] && { echo "FAIL: cannot determine default branch"; exit 2; }
current=$(git rev-parse --abbrev-ref HEAD)
[ "$current" = "$default" ] && blocked "on the default branch; run this from the session branch"

# 1. Everything session-close checks must pass first
echo "== session-close =="
bash "$here/session-close.sh" || blocked "session-close.sh failed; fix every FAIL first"

# 2. Mergeability and review state
pr=$(gh pr view --json number --jq .number 2>/dev/null) || blocked "cannot find the PR for this branch"
state=$(gh pr view --json mergeable,reviewDecision --jq '.mergeable + " " + (.reviewDecision // "")' 2>/dev/null) \
  || blocked "cannot read PR state"
echo "PR #$pr state: $state"
case "$state" in
  CONFLICTING*)  blocked "PR has merge conflicts" ;;
  *REVIEW_REQUIRED*|*CHANGES_REQUESTED*) blocked "PR needs human review before it can merge" ;;
esac

# 3. Checks: wait for the required ones; if none are required, wait for all; no CI at all counts as green
wait_checks() {
  local out rc
  out=$(timeout "$wait" gh pr checks --watch --interval 15 --required 2>&1); rc=$?
  if echo "$out" | grep -qi "no required checks reported"; then
    out=$(timeout "$wait" gh pr checks --watch --interval 15 2>&1); rc=$?
  fi
  echo "$out" | tail -n 20
  if [ "$rc" -eq 124 ]; then
    blocked "checks still pending after ${wait}s"
  elif [ "$rc" -ne 0 ]; then
    if echo "$out" | grep -qiE "no (required )?checks reported"; then
      echo "WARN: repo has no CI checks; relying on local verification and session-close"
    else
      blocked "checks are failing"
    fi
  fi
}

# 4. Branch protection may require an up-to-date branch: update it, then re-check, up to 3 times
tries=0
while :; do
  tries=$((tries + 1))
  [ "$tries" -gt 3 ] && blocked "$default keeps moving; could not get an up-to-date, green branch"
  git fetch --quiet origin "$default" 2>/dev/null
  if ! git merge-base --is-ancestor "origin/$default" HEAD; then
    echo "== branch is behind $default: updating =="
    gh pr update-branch >/dev/null || blocked "cannot update the branch (conflicts with $default?)"
    git pull --ff-only --quiet || blocked "could not fast-forward the session branch after the update"
  fi
  echo "== checks (waiting up to ${wait}s) =="
  wait_checks
  git fetch --quiet origin "$default" 2>/dev/null
  git merge-base --is-ancestor "origin/$default" HEAD && break
done

# 5. Merge (never --admin, never auto-merge)
echo "== merge ($method) =="
gh pr merge "--$method" --delete-branch || blocked "merge was refused (protection rule or conflict)"

# 6. Leave the repo on an up-to-date default branch
[ "$(git rev-parse --abbrev-ref HEAD)" != "$default" ] && git checkout -q "$default"
git pull --ff-only --quiet || echo "WARN: could not fast-forward $default"
git fetch --prune --quiet 2>/dev/null
# After a squash the branch is not an ancestor of main, so -d refuses; confirm the PR merged, then use -D
if git show-ref --verify --quiet "refs/heads/$current"; then
  [ "$(gh pr view "$pr" --json state --jq .state 2>/dev/null)" = "MERGED" ] \
    && git branch -D "$current" >/dev/null 2>&1
fi

# 7. Final verification
echo "== final state =="
bash "$here/session-open.sh" || { echo "FAIL: repo is not clean after merge"; exit 1; }
echo "MERGED: state Complete."