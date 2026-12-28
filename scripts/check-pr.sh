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
if [ -n "$(git status --porcelain)" ]; then
    echo "Note: uncommitted files are excluded from the pull request." >&2
fi
if git diff --quiet "$fork" HEAD --; then
    echo "No committed changes since the branches diverged." >&2
    exit 1
fi
git log --oneline "$base..HEAD" --
git diff --stat "$fork" HEAD --
git diff --check "$fork" HEAD --
