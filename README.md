# badge-practice

**Catch mistakes before a pull request.** This offline Git checker by RASOL shows
what you staged, what reviewers will see, and where a merge might conflict.
Use it in Termux on Android, or on Linux or macOS with Git and a POSIX shell.

## Try a one-minute Git lesson

Why does Git still flag extra spaces after you remove them in the editor? Run the demo to see it
happen, stage the correction, then compare two branches. On Android, install Git
in Termux with `pkg install git` first.

```sh
git clone https://github.com/ras0l/badge-practice.git
cd badge-practice
sh scripts/demo.sh
```

Only the initial download needs a connection. The demo creates its own temporary
repository, uses a local example author and removes the practice data on exit.
It skips the merge preview on older versions of Git. To run the test suite separately,
use `sh tests/check-pr.sh`.

| What do you want to check? | Command |
| --- | --- |
| The next commit | `sh scripts/check-pr.sh --staged` |
| Short report for a phone | `sh scripts/check-pr.sh --summary` |
| The current branch | `sh scripts/check-pr.sh` |
| Conflicts with main | `sh scripts/check-pr.sh --merge origin/main` |
| Files over 100 MiB | `sh scripts/check-pr.sh --max-mib 100` |

## Check before committing

After `git add`, run `sh scripts/check-pr.sh --staged --max-mib 100`.
This checks what is actually staged, including file sizes and whitespace,
even before the first commit. Later edits in your working directory stay out of
the check. Omit `--max-mib 100` to skip the size scan.

Use this mode on its own. A base branch and `--merge` apply to committed changes only.

## Check a branch

From the root of this clone, create a topic branch and commit your change.
Run `sh scripts/check-pr.sh` to compare it with the locally recorded default branch of `origin`.
The first line names the base. If `origin/HEAD` is absent, the checker tries `origin/main`.
A stale target produces an error so you can choose the right branch.

To use the checker in a different project, run it from that project's working tree.
For example, if the two clones are side by side, run `sh ../badge-practice/scripts/check-pr.sh`.
Pass a base such as `main` or `upstream/develop` to override the default. No fetch is needed
when the base is already available locally.

| Result | What to do |
| --- | --- |
| Commit list and file summary | Replace BASE with the displayed branch in `git diff BASE...HEAD`. |
| No committed changes | Check the branch and run `git status` to find uncommitted work. |
| Base unavailable | Fetch the remote or pass an existing local branch. |
| Ambiguous name | Use a full ref such as `refs/heads/main` or `refs/tags/main`. |
| Multiple merge bases | Inspect `git merge-base --all BASE HEAD`. Choose a specific commit if you want to review changes from that point. |
| Whitespace error | Fix the reported line and commit the correction. |

## Short reports for small screens

Use `sh scripts/check-pr.sh --summary main` to see how far the current branch
has diverged and how much the pull request changes. In this example, you made
two commits while someone else pushed one to main.

```text
Base: main
Ahead 2, behind 1
 1 file changed, 2 insertions(+)
```

**Ahead** counts commits unique to your branch. **Behind** counts commits unique
to the base. The file totals cover your changes since the common ancestor.
Combine `--summary` with `--staged` for just the staged totals. Errors still
include details so you can find the affected files.

## Preview merge conflicts

Run `sh scripts/check-pr.sh --merge origin/main` with a Git version that supports
`git merge-tree --write-tree`. The preview merges the two committed tips in a
temporary object directory. It leaves your checked-out files, index and branches
in place. A nonzero exit and a conflict warning mean the merge needs attention.
You can combine this with `--max-mib 100` before the base argument.

The preview uses local Git merge rules, including any configured merge drivers.
It cannot predict changes pushed since your last fetch or a server's review rules.
The ordinary check also flags unresolved conflicts already in your index.

## Find large files before pushing

Run `sh scripts/check-pr.sh --max-mib 100` in a full clone to check the
[GitHub file size limit](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github).
Use a smaller whole number for a stricter project limit, for example
`sh scripts/check-pr.sh --max-mib 10 upstream/main`.

The optional scan checks Git blobs introduced since the base, including files deleted
in later commits. It reports one representative path per oversized blob, its exact
size in bytes and its object ID. Use `git log --oneline --find-object=ID` with that ID
to locate the commits. Files exactly at the limit pass. Git LFS pointers are checked
at their pointer size. This does not measure the total push size.

## Offline operation

The checker disables Git transports and optional index refreshes for its own process.
If a partial clone lacks a required object, it stops so you can fetch it separately.
Use a trusted checkout. Local Git filters and hooks can still run.
The checker does not stage, commit or push files.
See the [contribution guide](CONTRIBUTING.md) for the complete workflow.
