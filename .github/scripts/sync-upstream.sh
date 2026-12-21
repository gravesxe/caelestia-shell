#!/usr/bin/env bash
# Merge upstream into the fork branch, build, and push. Run by
# .github/workflows/sync-upstream.yml, but also works locally.
#
# Clean merge + build passes -> pushed straight to the fork branch.
# Conflict                   -> aborted, an issue is opened, run fails.
# Build/checks fail          -> merge pushed to sync/upstream, PR opened, run fails.
#
# Env: UPSTREAM_URL (required), BRANCH (default custom), SKIP_BUILD=1, DRY_RUN=1,
#      CHECK_ONLY=1 (just build + run checks on the current branch, no merge)
set -uo pipefail

: "${UPSTREAM_URL:?set UPSTREAM_URL}"
BRANCH=${BRANCH:-custom}
SYNC=sync/upstream
DRY=${DRY_RUN:-0}

verify() {
  nix build "${BUILD_TARGET:-.#}" -o result -L || return 1
  if [ -f .github/scripts/sync-check.sh ]; then bash .github/scripts/sync-check.sh result || return 1; fi
}

if [ "${CHECK_ONLY:-0}" = 1 ]; then verify; exit $?; fi

git config user.name >/dev/null || git config user.name "github-actions[bot]"
git config user.email >/dev/null || git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "$UPSTREAM_URL"
git fetch -q upstream main

behind=$(git rev-list --count "$BRANCH"..upstream/main)
if [ "$behind" = 0 ]; then
  echo "Already up to date with upstream."
  exit 0
fi
echo "Upstream is $behind commit(s) ahead."

git switch -q "$BRANCH"
git switch -q -C "$SYNC"
git merge --no-commit --no-ff upstream/main || true

# Upstream's workflows (releases, image pushes, flake bumps) are useless here:
# always keep this fork's own.
git rm -rfq --cached .github/workflows >/dev/null 2>&1 || true
rm -rf .github/workflows
git checkout "$BRANCH" -- .github/workflows

# Repo-specific conflict handling (generated data, README, lock file...).
# shellcheck disable=SC1091
[ -f .github/scripts/sync-resolve.sh ] && . .github/scripts/sync-resolve.sh

conflicts=$(git diff --name-only --diff-filter=U)
if [ -n "$conflicts" ]; then
  echo "Unresolved conflicts:"; echo "$conflicts"
  git merge --abort
  git switch -q "$BRANCH"
  if [ "$DRY" != 1 ] && command -v gh >/dev/null; then
    if [ -z "$(gh issue list --search 'Upstream sync conflicts in:title' --state open --json number -q '.[].number')" ]; then
      gh issue create --title "Upstream sync conflicts" \
        --body "Merging upstream/main into \`$BRANCH\` conflicts in:

$(echo "$conflicts" | sed 's/^/- /')

Resolve locally: \`git fetch upstream && git merge upstream/main\`."
    fi
  fi
  exit 1
fi

git commit -q -m "Merge upstream/main"

if [ "${SKIP_BUILD:-0}" != 1 ]; then
  verify || {
    echo "Build or checks failed after merge."
    if [ "$DRY" != 1 ]; then
      git push -f origin "$SYNC"
      if [ -z "$(gh pr list --head "$SYNC" --state open --json number -q '.[].number')" ]; then
        gh pr create --base "$BRANCH" --head "$SYNC" --title "Upstream sync (checks failing)" \
          --body "Merging upstream/main into \`$BRANCH\` is clean but the Nix build or post-merge checks fail (see the workflow run). Fix on this branch, then merge."
      fi
    fi
    exit 1
  }
fi

if [ "$DRY" = 1 ]; then
  echo "DRY_RUN: would push $SYNC to origin/$BRANCH"
else
  git push origin "$SYNC:$BRANCH"
  git push origin --delete "$SYNC" >/dev/null 2>&1 || true
fi
