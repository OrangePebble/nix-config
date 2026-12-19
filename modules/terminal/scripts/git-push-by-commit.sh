#!/usr/bin/env bash
# Push one branch incrementally without changing the checkout or rewriting history.
set -euo pipefail

if (( $# != 2 )); then
    echo "Usage: $0 remote branch" >&2
    exit 2
fi
remote=$1
branch=$2
ref="refs/heads/$branch"
tracking="refs/remotes/$remote/$branch"
git remote get-url "$remote" >/dev/null
git show-ref --verify "$ref" >/dev/null
tip=$(git rev-parse "$ref")
# Refresh remote branch tips so reruns resume from successful pushes.
git fetch --prune "$remote" "+refs/heads/*:refs/remotes/$remote/*"

base=''
if git show-ref --verify --quiet "$tracking"; then
    base=$(git rev-parse "$tracking")
    # The final local tip must include the remote tip. If not, stop before
    # pushing anything: the histories need to be merged or rebased first.
    if ! git merge-base --is-ancestor "$base" "$tip"; then
        echo "Refusing to push $branch: remote branch is ahead or diverged. Reconcile it first." >&2
        exit 1
    fi
    if [[ $base == "$tip" ]]; then
        echo "$branch: already up to date."
        exit 0
    fi
    # Walk the branch's first-parent chain oldest first. A merge push also
    # uploads missing history from its other parents, so it can be larger.
    commits=$(git rev-list --first-parent --reverse "$tip" "^$base")
else
    # For a new remote branch, skip history already reachable from any of
    # this remote's branches; Git does not need to upload those objects again.
    commits=$(git rev-list --first-parent --reverse "$tip" --not --remotes="$remote")
fi

while IFS= read -r commit; do
    [[ -n $commit ]] || continue
    # Every intermediate push must also be a fast-forward. After merging the
    # remote into a diverged local branch, earlier first-parent commits may
    # not include the remote tip. Skip them; the later merge includes both
    # histories and uploads their missing objects together. The check above
    # ensures the final tip includes the remote tip, so we can reach it safely.
    if [[ -n $base ]] && ! git merge-base --is-ancestor "$base" "$commit"; then
        continue
    fi
    echo "$branch: pushing $(git show -s --format='%h %s' "$commit")"
    if ! git push "$remote" "$commit:$ref"; then
        echo 'Push failed; stopping. Rerun to resume from successful pushes.' >&2
        exit 1
    fi
    base=$commit
done <<< "$commits"

# If a new branch's entire history is already on the remote, the loop is empty.
# Still create the branch ref pointing to its tip.
if [[ $base != "$tip" ]]; then
    git push "$remote" "$tip:$ref"
fi
