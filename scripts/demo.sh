#!/bin/sh
# Practice a review locally. No remote, account or existing checkout required.
set -eu
unset CDPATH
checker=$(cd "$(dirname "$0")" && pwd -P)/check-pr.sh
test -r "$checker" || { echo "Place check-pr.sh beside demo.sh." >&2; exit 2; }

# A caller running from a hook may have exported repository-specific paths.
repo_vars=$(git rev-parse --local-env-vars)
unset $repo_vars
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=''
export GIT_PAGER=cat LC_ALL=C
export GIT_AUTHOR_NAME=Practice GIT_AUTHOR_EMAIL=practice@example.invalid
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
export TMPDIR="$tmp"
mkdir "$tmp/lesson"
cd "$tmp/lesson"
git init -q --template= -b main
echo "Shopping list" >list.txt
git add list.txt
git commit -qm "Start a shopping list"
git switch -qc fruit

printf '\n1. Why can a clean-looking file fail a check?\n'
printf 'Apples  \n' >>list.txt
git add list.txt
printf 'Shopping list\nApples\n' >list.txt
echo "We staged a line with two extra spaces and then fixed it in the editor."
echo '$ sh scripts/check-pr.sh --staged'
if sh "$checker" --staged >"$tmp/result" 2>&1; then
    echo "Expected a warning for the original staged line." >&2
    exit 1
fi
cat "$tmp/result"
grep -q 'trailing whitespace' "$tmp/result"

printf '\n2. Stage the correction so the commit includes it.\n'
echo '$ git add list.txt'
git add list.txt
echo '$ sh scripts/check-pr.sh --staged'
sh "$checker" --staged
git commit -qm "Add apples to the list"

printf '\n3. Preview the pull request against main.\n'
echo '$ sh scripts/check-pr.sh main'
sh "$checker" main

if git merge-tree -h 2>&1 | grep -q -- '--write-tree'; then
    printf '\n4. What if someone changed the same line on main?\n'
    git switch -q main
    echo "Oranges" >>list.txt
    git commit -qam "Add oranges to the list"
    git switch -q fruit
    echo '$ sh scripts/check-pr.sh --merge main'
    if sh "$checker" --merge main >"$tmp/result" 2>&1; then
        echo "Expected a conflict between the two additions." >&2
        exit 1
    fi
    cat "$tmp/result"
    grep -q 'Merge preview found conflicts' "$tmp/result"
    echo "Resolve list.txt by choosing one line or keeping both. No merge was started."
fi
printf '\nPractice complete. The temporary repository is removed on exit.\n'
