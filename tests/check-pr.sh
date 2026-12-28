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

expect_failure "Base unavailable" missing
expect_failure "No committed changes" main
sh "$check" --help >"$tmp/out"
grep -q 'Usage:' "$tmp/out"
expect_failure "Usage:" main extra
expect_failure "Usage:" --unknown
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
printf 'bad  \n' >>sample
git commit -qam whitespace
expect_failure "trailing whitespace" main
echo "All checks passed."
