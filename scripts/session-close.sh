#!/usr/bin/env bash
# session-close.sh | verify the session reached a clean terminal state.
# Exit 0: all checks pass. Exit 1: at least one FAIL; fix before reporting done.
# Optional env: VERSION_FILES (regex of files that hold the version / release notes).
set -u

IGNORE=${IGNORE_BRANCH_REGEX:-'^(origin/)?(dependabot/|release-please--)'}
VERSION_FILES=${VERSION_FILES:-'^(CHANGELOG\.md|VERSION|package\.json|pyproject\.toml|Cargo\.toml|app\.json)$'}
fails=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; fails=$((fails + 1)); }
warn() { echo "WARN: $1"; }

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "FAIL: not a git repo"; exit 2; }
git fetch --prune --quiet 2>/dev/null || warn "git fetch failed; remote checks may be stale"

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

# 1. Branch
if [ "$current" = "$default" ]; then
  fail "on the default branch; work must be on a session branch"
  echo "RESULT: $fails FAIL"; exit 1
fi
pass "on session branch '$current'"
if echo "$current" | grep -Eq '^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert|spike)/[a-z0-9-]+$'; then
  pass "branch name matches <type>/<theme-slug>"
else
  fail "branch name should be <type>/<theme-slug>, e.g. feat/town-economy"
fi

# 2. Clean tree
if [ -z "$(git status --porcelain)" ]; then pass "working tree clean"
else fail "uncommitted or untracked changes:"; git status --short | sed 's/^/    /'; fi

# 3. Commits ahead of default
ahead=$(git rev-list --count "$base..HEAD")
if [ "$ahead" -ge 1 ]; then pass "$ahead commit(s) ahead of $default"
else fail "no commits ahead of $default"; fi

# 4. Pushed, upstream set
up=$(git rev-parse --abbrev-ref "@{upstream}" 2>/dev/null)
if [ -z "$up" ]; then fail "no upstream set (run: git push -u origin $current)"
else
  unpushed=$(git rev-list --count "$up..HEAD")
  if [ "$unpushed" -eq 0 ]; then pass "all commits pushed to $up"
  else fail "$unpushed unpushed commit(s)"; fi
fi

# 5. Commit hygiene
re='^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([^)]+\))?!?: .+'
bad=0
while IFS= read -r line; do
  sha=${line%% *}; subj=${line#* }
  echo "$subj" | grep -Eq "$re" || { fail "non-conventional subject: $sha $subj"; bad=1; }
  [ "${#subj}" -le 72 ] || { fail "subject over 72 chars: $sha"; bad=1; }
done < <(git log --no-merges --format='%h %s' "$base..HEAD")
[ "$bad" -eq 0 ] && pass "commit subjects are conventional and within 72 chars"
if git log --format='%B' "$base..HEAD" | grep -Eiq 'co-authored-by|generated (with|by)'; then
  fail "AI attribution or co-author trailer found in commit messages"
else pass "no attribution trailers"; fi

# 6. Version and release notes
if grep -rqs 'release-please' .github/workflows release-please-config.json .release-please-manifest.json 2>/dev/null; then
  if git diff --name-only "$base...HEAD" | grep -qx 'CHANGELOG.md'; then
    fail "CHANGELOG.md is owned by release-please; do not edit it in a session"
  else pass "version and changelog left to release-please"; fi
elif git diff --name-only "$base...HEAD" | grep -Eq "$VERSION_FILES"; then
  pass "version or release-notes file changed"
else fail "no version or release-notes change (set VERSION_FILES if your files differ)"; fi

# 7. Stray branches and stashes
stray=$(git for-each-ref --format='%(refname:short)' --no-merged "$base" refs/heads \
        | grep -vxF -e "$current" -e "$default")
if [ -z "$stray" ]; then pass "no stray local branches"
else fail "stray local branches:"; echo "$stray" | sed 's/^/    /'; fi
strayr=$(git for-each-ref --format='%(refname:short)' --no-merged "$base" refs/remotes/origin \
         | grep -vxF -e "origin/$current" -e "origin/$default" -e "origin/HEAD" -e "origin" \
         | grep -Ev "$IGNORE")
if [ -z "$strayr" ]; then pass "no stray remote branches"
else fail "stray remote branches:"; echo "$strayr" | sed 's/^/    /'; fi
[ "$(git stash list | wc -l)" -eq 0 ] && pass "no stashes" || fail "stash entries present"

# 8. PR
if command -v gh >/dev/null 2>&1; then
  if gh pr view --json url --jq .url >/dev/null 2>&1; then pass "PR is open: $(gh pr view --json url --jq .url)"
  else fail "no PR for this branch (run: gh pr create)"; fi
else warn "gh not installed; confirm the PR exists manually"; fi

echo "RESULT: $fails FAIL"
[ "$fails" -eq 0 ]