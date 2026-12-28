#!/bin/sh
set -eu
check=$(cd "$(dirname "$0")/.." && pwd)/scripts/check-pr.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
git init -q -b main
git config user.name Test
git config user.email test@example.invalid
git config commit.gpgsign false
git commit -qm initial --allow-empty
git switch -qc topic

expect_failure() {
    if sh "$check" "$1" >out 2>&1; then
        echo "Unexpected success for $1" >&2
        exit 1
    fi
    grep -Fq "$2" out || { cat out; exit 1; }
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
sh "$check" >out 2>err
grep -q sample out
if grep -q other out; then exit 1; fi
grep -q uncommitted err
printf 'bad  \n' >>sample
git commit -qam whitespace
expect_failure main "trailing whitespace"
echo "All checks passed."
