#!/bin/sh
set -eu
# Git hooks export paths that could redirect git init and commits to the caller.
unset CDPATH
repo_vars=$(git rev-parse --local-env-vars)
# Git supplies one variable name per line. Split them into arguments to unset.
unset $repo_vars
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=C

check=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-pr.sh
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
# Keep temporary scan and merge files inside this absolute path after cd.
export TMPDIR="$tmp"
mkdir "$tmp/repo"
cd "$tmp/repo"
git init -q --template= -b main
git config user.name Test
git config user.email test@example.invalid
git config commit.gpgsign false
git commit -qm initial --allow-empty
git switch -qc topic

expect_failure() {
    message=$1
    shift
    if sh "$check" "$@" >"$tmp/out" 2>&1; then
        echo "Unexpected success for $*" >&2
        exit 1
    fi
    grep -Fq "$message" "$tmp/out" || { cat "$tmp/out"; exit 1; }
}

# Staged checks must also work before the very first commit, with no remote.
(
    mkdir "$tmp/new"
    cd "$tmp/new"
    git init -q --template= -b main
    expect_failure "No staged changes" --staged
    expect_failure "Use --staged without" --staged main
    expect_failure "Use --staged without" --merge --staged
    printf 'bad  \n' >"first file"
    git add "first file"
    echo clean >"first file"
    expect_failure "trailing whitespace" --staged
    git add "first file"
    printf 'bad  \n' >"first file"
    sh "$check" --summary --staged >"$tmp/out"
    grep -q '1 file changed' "$tmp/out"
    if grep -Eq 'first file|Ahead' "$tmp/out"; then exit 1; fi
    cp .git/index "$tmp/pristine"
    sh "$check" --staged >"$tmp/out"
    grep -q 'first file' "$tmp/out"
    git config diff.relative true
    mkdir nested
    (cd nested && sh "$check" --staged --max-mib 1) >"$tmp/out"
    grep -q 'first file' "$tmp/out"
    cmp "$tmp/pristine" .git/index
)

expect_failure "Base unavailable" missing
expect_failure "No committed changes" main
sh "$check" --help >"$tmp/out"
grep -q 'Usage:' "$tmp/out"
expect_failure "Usage:" main extra
expect_failure "Usage:" --unknown
expect_failure "Expected a positive" --max-mib
expect_failure "Expected a positive" --max-mib 0
expect_failure "Expected a positive" --max-mib 1.5
printf 'example\n' >sample
git add sample
git commit -qm example
git switch -q main
echo upstream >other
git add other
git commit -qm upstream
git update-ref refs/remotes/origin/main HEAD
git switch -q topic
sh "$check" >"$tmp/out" 2>"$tmp/err"
grep -Fxq "Base: origin/main" "$tmp/out"
grep -q sample "$tmp/out"
if grep -q other "$tmp/out"; then exit 1; fi
if grep -q uncommitted "$tmp/err"; then exit 1; fi

# In summary mode, distinguish commits on each side without listing details.
sh "$check" --summary main >"$tmp/out"
grep -Fxq 'Ahead 1, behind 1' "$tmp/out"
grep -q '1 file changed' "$tmp/out"
if grep -Eq 'sample|example|upstream|other' "$tmp/out"; then exit 1; fi
sh "$check" --max-mib 1 --summary HEAD~1 >"$tmp/out"
grep -Fxq 'Ahead 1, behind 0' "$tmp/out"

# A tag sharing a branch name can silently reverse the result.
git tag main HEAD
git config core.warnAmbiguousRefs false
expect_failure "Use an explicit base" main
sh "$check" refs/heads/main >"$tmp/out"
grep -q sample "$tmp/out"
expect_failure "No committed changes" refs/tags/main
git tag -d main >/dev/null
git config --unset core.warnAmbiguousRefs

# Two independent merges of the same tips have two best common ancestors.
(
    left=$(git commit-tree 'HEAD^{tree}' -p HEAD -p main -m left)
    right=$(git commit-tree 'main^{tree}' -p main -p HEAD -m right)
    git switch -q --detach "$left"
    expect_failure "Multiple merge bases" "$right"
    git switch -q topic
)

# Check both a mergeable pair of branches and an add/add conflict.
(
    git switch -q -c conflicting main
    echo upstream >sample
    git add sample
    git commit -qm conflicting
    git switch -q topic
    if git merge-tree -h 2>&1 | grep -q -- '--write-tree'; then
        cp .git/index "$tmp/initial-index"
        git show-ref >"$tmp/initial-refs"
        git count-objects -v >"$tmp/initial-count"
        sh "$check" --merge --max-mib 1 main >"$tmp/out"
        grep -q "no conflicts" "$tmp/out"
        expect_failure "Merge preview found conflicts" --merge conflicting
        grep -Fxq sample "$tmp/out"
        git count-objects -v >"$tmp/final-count"
        git show-ref >"$tmp/final-refs"
        cmp "$tmp/initial-index" .git/index
        cmp "$tmp/initial-refs" "$tmp/final-refs"
        cmp "$tmp/initial-count" "$tmp/final-count"
        test -z "$(git status --porcelain)"
    fi
    if git merge --no-edit conflicting >"$tmp/merge" 2>&1; then exit 1; fi
    expect_failure "Unresolved conflicts" main
    expect_failure "Unresolved conflicts" --staged
    git merge --abort
)

# Reading a changed timestamp must not rewrite the index.
touch -t 202001010000 sample
cp .git/index "$tmp/index-before"
sh "$check" main >"$tmp/out"
cmp "$tmp/index-before" .git/index

# Make a partial clone with one blob available only from a local test remote.
git config uploadpack.allowFilter true
git clone -q --template= --no-local --filter=blob:none --no-checkout . "$tmp/partial"
(
    cd "$tmp/partial"
    git rev-list --objects HEAD --missing=print >"$tmp/before"
    grep -q '^?' "$tmp/before"
    if sh "$check" origin/main >"$tmp/out" 2>&1; then
        echo "Check succeeded despite missing local file content" >&2
        exit 1
    fi
    git rev-list --objects HEAD --missing=print >"$tmp/after"
    cmp "$tmp/before" "$tmp/after"
)

# A cached default wins over origin/main. An explicit base wins over both.
git update-ref refs/remotes/origin/master main
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/master
git update-ref refs/remotes/origin/main HEAD
sh "$check" >"$tmp/out" 2>"$tmp/err"
grep -Fxq "Base: origin/master" "$tmp/out"
expect_failure "No committed changes" origin/main

# A stale default should prompt for a base instead of comparing the wrong one.
git update-ref -d refs/remotes/origin/master
expect_failure "Base unavailable (origin/master)"
sh "$check" main >"$tmp/out"
grep -Fxq "Base: main" "$tmp/out"

# A failed status command must never count as a clean working tree.
printf 'invalid index' >"$tmp/bad-index"
(
    export GIT_INDEX_FILE="$tmp/bad-index"
    expect_failure "Cannot inspect the working tree" main
)

# Include new files even when the user's normal status display hides them.
git config status.showUntrackedFiles no
echo pending >untracked
sh "$check" main >"$tmp/out" 2>"$tmp/err"
grep -q uncommitted "$tmp/err"
rm untracked
git config --unset status.showUntrackedFiles
echo pending >>sample
sh "$check" main >"$tmp/out" 2>"$tmp/err"
grep -q uncommitted "$tmp/err"
git restore sample
# A blob exactly at the cap passes. One byte over fails even after removal.
dd if=/dev/zero of="file with spaces" bs=1024 count=1024 2>/dev/null
git add "file with spaces"
git commit -qm boundary
sh "$check" --max-mib 1 main >"$tmp/out"
printf x >>"file with spaces"
git add "file with spaces"
# A later working tree edit cannot hide a large file that is already staged.
echo small >"file with spaces"
expect_failure "Exceeds 1 MiB: ./file with spaces (1048577 bytes" --staged --max-mib 1
git restore "file with spaces"
git commit -qm oversize
git rm -q "file with spaces"
sh "$check" --max-mib 1 --staged >"$tmp/out"
git commit -qm removed
expect_failure "Exceeds 1 MiB: file with spaces (1048577 bytes" --max-mib 1 main
grep -Eq 'blob [0-9a-f]+\)$' "$tmp/out"
sh "$check" main >"$tmp/out"
git branch after-removal
echo next >>sample
git commit -qam next
sh "$check" --max-mib 1 after-removal >"$tmp/out"

printf 'bad  \n' >>sample
git commit -qam whitespace
expect_failure "trailing whitespace" main
expect_failure "trailing whitespace" --summary main
# Even a demo launched by a hook must leave the caller's checkout alone.
git show-ref >"$tmp/demo-refs"
cp .git/index "$tmp/demo-index"
GIT_DIR="$PWD/.git" GIT_WORK_TREE="$PWD" GIT_INDEX_FILE="$PWD/.git/index" \
    sh "$(dirname "$check")/demo.sh" >"$tmp/demo-output"
grep -q "Practice complete" "$tmp/demo-output"
git show-ref >"$tmp/after-demo"
cmp "$tmp/demo-refs" "$tmp/after-demo"
cmp "$tmp/demo-index" .git/index
test -z "$(git status --porcelain)"
echo "All checks passed."
