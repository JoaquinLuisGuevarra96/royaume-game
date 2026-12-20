#!/usr/bin/env bash
# session-open.sh | verify the repo is clean before a session starts.
# Exit 0: clean, safe to plan. Exit 1: leftovers found, reconcile first.
set -u

# Bot branches/PRs (dependabot, release-please) are not leftovers from an agent session.
IGNORE=${IGNORE_BRANCH_REGEX:-'^(origin/)?(dependabot/|release-please--)'}
issues=0
flag() { echo "RECONCILE: $1"; issues=$((issues + 1)); }

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "FAIL: not a git repo"; exit 2; }

git fetch --prune --quiet 2>/dev/null || echo "WARN: git fetch failed (offline or no remote); results may be stale"

default=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')
if [ -z "$default" ]; then
  for b in main master; do
    git show-ref --verify --quiet "refs/heads/$b" && default=$b && break
  done
fi
[ -z "$default" ] && { echo "FAIL: cannot determine default branch"; exit 2; }
base="origin/$default"
git show-ref --verify --quiet "refs/remotes/$base" || base="$default"

current=$(git rev-parse --abbrev-ref HEAD)
echo "default branch: $default | current branch: $current"

# 1. Working tree
if [ -n "$(git status --porcelain)" ]; then
  flag "working tree has uncommitted or untracked changes:"
  git status --short | sed 's/^/    /'
fi

# 2. Current branch
if [ "$current" != "$default" ]; then
  flag "not on $default (on '$current'); a previous session may be unfinished"
fi

# 3. Unpushed commits on any local branch
while read -r br; do
  up=$(git rev-parse --abbrev-ref "$br@{upstream}" 2>/dev/null)
  if [ -z "$up" ]; then
    [ "$br" != "$default" ] && flag "local branch '$br' has no upstream (never pushed)"
  else
    ahead=$(git rev-list --count "$up..$br")
    [ "$ahead" -gt 0 ] && flag "local branch '$br' has $ahead unpushed commit(s)"
  fi
done < <(git for-each-ref --format='%(refname:short)' refs/heads)

# 4. Local branches not merged into the default branch
while read -r br; do
  [ "$br" = "$default" ] && continue
  flag "local branch '$br' is not merged into $default"
done < <(git for-each-ref --format='%(refname:short)' --no-merged "$base" refs/heads)

# 5. Remote branches not merged into the default branch
while read -r br; do
  case "$br" in origin/HEAD|"origin/$default"|origin) continue ;; esac
  echo "$br" | grep -Eq "$IGNORE" && continue
  flag "remote branch '$br' is not merged into $default"
done < <(git for-each-ref --format='%(refname:short)' --no-merged "$base" refs/remotes/origin)

# 6. Stashes
n=$(git stash list | wc -l)
[ "$n" -gt 0 ] && flag "$n stash entr$( [ "$n" -eq 1 ] && echo y || echo ies ) present"

# 7. Open PRs (only if gh is available)
if command -v gh >/dev/null 2>&1; then
  while IFS=$'\t' read -r head line; do
    [ -z "$head" ] && continue
    if echo "$head" | grep -Eq "$IGNORE"; then echo "INFO: bot PR left alone: $line"
    else flag "open PR awaiting merge: $line"; fi
  done < <(gh pr list --state open --json number,title,headRefName \
           --jq '.[] | "\(.headRefName)\t#\(.number) \(.title)"' 2>/dev/null)
fi

# 8. Behind the default branch
if [ "$current" = "$default" ]; then
  behind=$(git rev-list --count "$default..$base" 2>/dev/null || echo 0)
  [ "$behind" -gt 0 ] && flag "$default is $behind commit(s) behind $base (fast-forward when the tree is clean)"
fi

if [ "$issues" -eq 0 ]; then
  echo "NEXT: step [0] AGENDA: give the Director the project state summary (docs/ORCHESTRATION.md 6.1 A1.1)."
  echo "OK: repo is clean. Safe to start planning."
  exit 0
fi
echo "FAIL: $issues issue(s). Reconcile before planning new work."
exit 1