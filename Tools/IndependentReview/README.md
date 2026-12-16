# Independent review of supervision

This folder holds an independent check of whether Kessik saves the owner supervision: whether the
owner can tell what happened, whether they must act, which task a reply reaches and whether a
suggestion lands where it says. It was written by workspace 91505 on 2026-12-15. The results are in
`REPORT.md`.

The expected answers are not in this repository. The frozen cases, the test source and the mutant
list live in a private folder outside every repository and worktree, so an evaluated worker cannot
read them. This folder holds only the tools that run them and the report.

## Run it on one revision

```
Tools/IndependentReview/prepare.sh <revision> <private-dir> [<private-dir>/mutants.tsv]
```

The script takes a committed revision only (`git archive`), unpacks it into
`<private-dir>/snapshots/run-<sha>`, adds the private test file to the `KessikHomeTests` target of
that copy, runs `xcodegen` there and prints one `xcodebuild test` command. Run that command as its
own command, so the project's slot hook can queue it for the shared simulator. Build products,
derived data and the result bundle stay inside the snapshot. Nothing in a worktree, an index or the
primary checkout changes.

```
Tools/IndependentReview/summarize.sh <log>            # one line per test, then the counts
Tools/IndependentReview/summarize.sh <log-a> <log-b>  # only the tests whose verdict differs
```

On the owner's mini the private folder is `~/Developer/sandbox/kessik-independent-review-91505/frozen`.
Its `CASES.md` has sha256 `d65f41d07590d5b8ade0d53c1995d415ed184d37e575f2b9e2eccac78481b6c4`, and
`HARNESS.sha256` records the digest of each version of the test source and the mutant list.

## Case index

The frozen set has 30 cases, E01 to E30, written from the item promises before any product source
was read. This index names the topic of each case and leaves out the expected answer.

| Cases | Topic | Items it crosses |
|---|---|---|
| E01, E13-E16 | One optimistic final line under different evidence, on Home and on the task page | 162, 163, 177, 182 |
| E02-E04, E26, E27 | Which task a loose question reaches; ordinary questions | 161, 171, 181, 187 |
| E05-E07 | A task question interrupted by a lost connection, a project switch or an account switch | 172 |
| E08-E10 | A reply to a worker whose question changes, two workers with one question, a correction | 167, 171 |
| E11, E12 | A personal note against a worker request, an interrupted note | 173, 188 |
| E17-E20 | A failed read, a true empty list, a retry, an account switch | 178, 186 |
| E21-E25 | Suggestion buttons: target, quotation, removed target, account, double tap | 166, 184 |
| E28 | The overnight digest | 168 |
| E29 | Chat search | 176 |
| E30 | Progress claims in the assistant | 169 purpose only |

Test methods named `test_Exx` bind a frozen case. Methods named `testX` are probes written after
the freeze. The report counts them apart.
