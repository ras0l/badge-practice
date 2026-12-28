# badge-practice

Practice pull requests for GitHub achievements with a small offline Git checker by RASOL.
Preview your branch from a terminal on Android, Linux or macOS before opening a pull request.

## Try it without pushing anything

In a fresh directory with Git and a POSIX shell installed, run the following commands.
On Android, use Termux and install Git with `pkg install git`.

```sh
git clone https://github.com/ras0l/badge-practice.git
cd badge-practice
sh tests/check-pr.sh
```

The tests create a temporary Git repository and print **All checks passed.** on success.

## Check a branch

From the root of this clone, create a topic branch and commit your change.
Run `sh scripts/check-pr.sh` to compare it with the last fetched `origin/main`.
Use `sh scripts/check-pr.sh main` to compare with a local branch instead.

| Result | What to do |
| --- | --- |
| Commit list and file summary | Inspect the content with `git diff origin/main...HEAD`. |
| No committed changes | Check the branch and run `git status` to find uncommitted work. |
| Base unavailable | Fetch the remote or pass an existing local branch. |
| Whitespace error | Fix the reported line and commit the correction. |

The checker reads local Git history. It does not stage, commit or push files.
See the [contribution guide](CONTRIBUTING.md) for the complete workflow.
