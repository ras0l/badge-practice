# Practice a pull request

Use a local clone of your fork, or this repository if you have write access.
On Termux, install Git with `pkg install git` and keep the clone in your home directory.
Run these commands from the project root.

## Start a branch

Check `git status` first. Save unfinished work before switching branches.

```sh
git fetch origin
git switch -c clarify-example origin/main
```

Pick a specific problem. For example, reproduce a confusing error and improve its message.
Stage only the intended files, replacing PATH with a real filename.

```sh
git add -- PATH
git diff --cached
sh scripts/check-pr.sh --staged --max-mib 100
git commit -m "Explain when the base branch is missing"
```

## Check what reviewers will see

```sh
sh scripts/check-pr.sh origin/main
git diff origin/main...HEAD
sh tests/check-pr.sh
```

The first command shows committed changes since the common ancestor and checks whitespace.
This example targets `origin/main` explicitly. Omit the argument to use the cached remote default, or pass `main` to compare with a local branch.
A warning about uncommitted files means those edits will stay on your device.
The tests use a temporary repository and remove it on exit.

## Publish and verify

Run `git push -u origin HEAD`. Open a pull request targeting the intended main branch.
Describe the problem, the change and how you checked it. Inspect **Files changed** for unrelated edits or private data.
After merging, verify the result on the default branch and update your local copy with
`git switch main` followed by `git pull --ff-only` if origin is the merge target.
