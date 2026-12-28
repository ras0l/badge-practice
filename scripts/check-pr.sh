#!/bin/sh
# Run from the repository root with sh scripts/check-pr.sh [--summary] [--merge] [--max-mib N] [base]
set -eu
# Apply to every Git subprocess, including status and ordinary diffs.
# Blocking Git transports also covers versions without GIT_NO_LAZY_FETCH.
export GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL='' GIT_OPTIONAL_LOCKS=0

usage() {
    echo "Usage: sh scripts/check-pr.sh [--summary] [--merge] [--max-mib N] [base]"
    echo "       sh scripts/check-pr.sh --staged [--summary] [--max-mib N]"
    echo "Defaults to the local origin/HEAD target, then origin/main."
    echo "Use --summary to show totals instead of listing commits and files."
    echo "Use --merge to preview conflicts without merging the branch."
    echo "Use --max-mib 100 to check file sizes in new commits or staged edits."
}

limit=
preview=no
summary=no
staged=no
while [ "$#" -gt 0 ]; do
    case "$1" in
        --merge) preview=yes; shift ;;
        --summary) summary=yes; shift ;;
        --staged) staged=yes; shift ;;
        --max-mib)
            limit=${2-}
            case "$limit" in
                ''|0*|*[!0-9]*|??????????*)
                    echo "Expected a positive whole number of MiB (1 to 999999999)." >&2
                    exit 2 ;;
            esac
            shift 2 ;;
        -h|--help) usage; exit 0 ;;
        ''|-*) usage >&2; exit 2 ;;
        *) break ;;
    esac
done

if [ -n "$limit" ] || [ "$preview" = yes ]; then
    scratch=$(mktemp -d)
    scratch=$(CDPATH='' cd "$scratch" && pwd -P)
    trap 'rm -rf "$scratch"' EXIT
fi

reject_conflicts() {
    unmerged=$(git ls-files --unmerged -- ':/')
    if [ -n "$unmerged" ]; then
        echo "Unresolved conflicts in the index. Inspect git status before continuing." >&2
        exit 1
    fi
}

check_sizes() {
    git cat-file --batch-check='%(objecttype) %(objectsize) %(objectname) %(rest)' \
        <"$scratch/objects" >"$scratch/sizes"
    awk -v limit="$limit" '
        $1 !~ /^(commit|tree|tag|blob)$/ {
            print "Incomplete object data. Check that the clone has full history."
            failed = 2
            exit
        }
        $1 == "blob" && $2 > limit * 1048576 {
            size = $2
            oid = $3
            sub(/^blob [0-9]+ [0-9a-f]+ /, "")
            printf "Exceeds %s MiB: %s (%s bytes, blob %s)\n", limit, $0, size, oid
            failed = 1
        }
        END { exit failed + 0 }
    ' "$scratch/sizes" >&2
}

require_changes() {
    if git diff --no-relative --no-ext-diff --no-textconv --quiet "$@" --; then
        echo "$empty_message" >&2
        exit 1
    else
        result=$?
        # A quiet diff returns 1 for changes. Other errors must stop the check.
        if [ "$result" -ne 1 ]; then exit "$result"; fi
    fi
}

report_diff() {
    stat_option=--stat
    if [ "$summary" = yes ]; then stat_option=--shortstat; fi
    git diff --no-relative --no-ext-diff --no-textconv "$stat_option" "$@" -- || {
        echo "Cannot read the local diff. In a partial clone, check for missing objects." >&2
        exit 2
    }
    git diff --no-relative --no-ext-diff --no-textconv --check "$@" --
}

if [ "$staged" = yes ]; then
    if [ "$preview" = yes ] || [ "$#" -ne 0 ]; then
        echo "Use --staged without --merge or a base." >&2
        exit 2
    fi
    reject_conflicts
    empty_message="No staged changes. Use git add to select files first."
    set -- --cached --ita-invisible-in-index
    require_changes "$@"
    if [ -n "$limit" ]; then
        # Raw records give the staged object ID even when the file has since
        # changed on disk. Exclude deletions and submodule commit pointers.
        git diff "$@" --raw --no-color --no-abbrev --no-renames --no-relative \
            --no-ext-diff --no-textconv --diff-filter=AMT -- >"$scratch/raw"
        awk '$2 != "160000" {
            oid = $4
            sub(/^[^\t]*\t/, "")
            print oid " ./" $0
        }' "$scratch/raw" >"$scratch/objects"
        check_sizes
    fi
    echo "Staged changes only"
    report_diff "$@"
    exit 0
fi

case $# in
    0)
        # Use the cached symbolic ref without contacting the remote.
        base_ref=$(git symbolic-ref -q refs/remotes/origin/HEAD) ||
            base_ref=refs/remotes/origin/main
        ;;
    1) base_ref=$1 ;;
    *) usage >&2; exit 2 ;;
esac

base_name=${base_ref#refs/remotes/}
# Quiet mode hides the warning when a branch and a tag share a name.
# Accept only a bare object ID, without matching localized warning text.
base=$(git -c core.warnAmbiguousRefs=true rev-parse --verify --end-of-options \
    "${base_ref}^{commit}" 2>&1) || {
    echo "Base unavailable ($base_name). Fetch the branch or pass a local ref." >&2
    exit 2
}
case "$base" in
    *[!0-9a-f]*)
        printf '%s\n' "$base" >&2
        echo "Use an explicit base such as refs/heads/main or a full commit ID." >&2
        exit 2 ;;
esac
head=$(git rev-parse --verify --quiet 'HEAD^{commit}') || {
    echo "No commit at HEAD. Create a commit before checking a branch." >&2
    exit 2
}
printf 'Base: %s\n' "$base_name"
fork=$(git merge-base --all "$base" "$head") || {
    echo "No shared history. Check the base and clone depth." >&2
    exit 2
}
case "$fork" in
    *[!0-9a-f]*)
        echo "Multiple merge bases. Pass the intended common ancestor as the base." >&2
        exit 2 ;;
esac
status=$(git status --porcelain --untracked-files=normal) || {
    echo "Cannot inspect the working tree. Check git status before continuing." >&2
    exit 2
}
if [ -n "$status" ]; then
    reject_conflicts
    echo "Note: uncommitted files are excluded from the pull request." >&2
fi

# Inspect the range before the final diff. A later deletion can hide a large
# blob from the diff while leaving it in the commits that would be pushed.
if [ -n "$limit" ]; then
    git rev-list --objects "$base..$head" >"$scratch/objects"
    check_sizes
fi

empty_message="No committed changes since the branches diverged."
require_changes "$fork" "$head"

if [ "$preview" = yes ]; then
    # merge-tree can create objects. Redirect those writes to a temporary
    # store and borrow the real objects through Git's alternates mechanism.
    mkdir -p "$scratch/objects-db/info"
    git rev-parse --path-format=absolute --git-path objects >"$scratch/objects-db/info/alternates"
    if GIT_OBJECT_DIRECTORY="$scratch/objects-db" git merge-tree --write-tree \
        --name-only --no-messages "$base" "$head" >"$scratch/merge"; then
        echo "Merge preview: no conflicts between the two commits."
    else
        result=$?
        if [ "$result" -ne 1 ]; then
            echo "Merge preview failed. Check Git support for merge-tree --write-tree." >&2
            exit 2
        fi
        echo "Merge preview found conflicts." >&2
        # The first line is the temporary result tree. Some conflicts have no paths.
        sed '1d' "$scratch/merge" >&2
        exit 1
    fi
fi

if [ "$summary" = yes ]; then
    # Left and right are the commits unique to HEAD and the base respectively.
    counts=$(git rev-list --left-right --count "$head...$base")
    printf 'Ahead %s, behind %s\n' "${counts%%[[:space:]]*}" "${counts##*[[:space:]]}"
else
    git log --oneline "$base..$head" --
fi
report_diff "$fork" "$head"
