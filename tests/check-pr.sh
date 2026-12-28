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
    if sh "$check" "$1" >"$tmp/out" 2>&1; then
        echo "Unexpected success for $1" >&2
        exit 1
    fi
    grep -Fq "$2" "$tmp/out" || { cat "$tmp/out"; exit 1; }
}

expect_failure missing "Base unavailable"
expect_failure main "No committed changes"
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
grep -q sample "$tmp/out"
if grep -q other "$tmp/out"; then exit 1; fi
if grep -q uncommitted "$tmp/err"; then exit 1; fi
# A failed status command must never count as a clean working tree.
printf 'invalid index' >"$tmp/bad-index"
(
    export GIT_INDEX_FILE="$tmp/bad-index"
    expect_failure main "Cannot inspect the working tree"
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
expect_failure main "trailing whitespace"
echo "All checks passed."
