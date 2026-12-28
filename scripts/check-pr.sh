#!/bin/sh
# Run from the repository root with sh scripts/check-pr.sh [base]
set -eu
usage() {
    echo "Usage: sh scripts/check-pr.sh [base]"
    echo "Defaults to the local origin/HEAD target, then origin/main."
}

case $# in
    0)
        # Use the cached symbolic ref without contacting the remote.
        base_ref=$(git symbolic-ref -q refs/remotes/origin/HEAD) ||
            base_ref=refs/remotes/origin/main
        ;;
    1)
        case "$1" in
            -h|--help) usage; exit 0 ;;
            ''|-*) usage >&2; exit 2 ;;
            *) base_ref=$1 ;;
        esac
        ;;
    *) usage >&2; exit 2 ;;
esac

base_name=${base_ref#refs/remotes/}
base=$(git rev-parse --verify --quiet --end-of-options "${base_ref}^{commit}") || {
    echo "Base unavailable ($base_name). Fetch the branch or pass a local ref." >&2
    exit 2
}
printf 'Base: %s\n' "$base_name"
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
