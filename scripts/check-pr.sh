#!/bin/sh
# Run from the repository root with sh scripts/check-pr.sh [base]
set -eu
base=$(git rev-parse --verify --end-of-options "${1:-origin/main}^{commit}") || {
    echo "Base unavailable. Fetch origin or pass a local branch." >&2
    exit 2
}
fork=$(git merge-base "$base" HEAD) || {
    echo "No shared history. Check the base and clone depth." >&2
    exit 2
}
status=$(git status --porcelain --untracked-files=normal) || {
    echo "Cannot inspect the working tree. Check git status before continuing." >&2
    exit 2
}
if [ -n "$status" ]; then
    echo "Note: uncommitted files are excluded from the pull request." >&2
fi
if git diff --quiet "$fork" HEAD --; then
    echo "No committed changes since the branches diverged." >&2
    exit 1
else
    result=$?
    # A quiet diff returns 1 for changes. Other errors must stop the check.
    if [ "$result" -ne 1 ]; then exit "$result"; fi
fi
git log --oneline "$base..HEAD" --
git diff --stat "$fork" HEAD --
git diff --check "$fork" HEAD --
