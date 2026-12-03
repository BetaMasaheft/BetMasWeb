# Golden labels: what the check is and what to do when it fails

This page is for project staff. You do not need a local eXist or any code
skills to refresh the check.

## What the check is

BetMas shows a **label** for each record: for a manuscript something like
`London, British Library, BL Oriental 4849`; for an institution its name.
Labels are built from the TEI records and the place and institution lists.

The **golden labels** are about 100 of these labels written down in advance
(`test/xqs/catalog-golden-labels.xml`): manuscripts from many libraries, works,
persons, places, narratives, studies and institutions, plus a few records with
known gaps. On every pull request the automatic checks (the **eXist** workflow,
job "Bats and XQSuite") build the labels again from the real data and compare
them with the written-down list. If a label differs, the check goes red.

The list was taken from real records, so it is only as current as the data on
the day it was made. Records change, and then the list has to be refreshed.

## How to read a failure

Open the failed job, find the test `label-mismatches`. Each line is one label
that differs:

```
BLorient4849 | London, British Library, BL Oriental 4849 | London, British Library, Or. 4849
```

That is `record id | expected label | label produced now`. Several lines mean
several records moved. Two other tests can fail:

- `record-ids-resolve-in-expanded` lists a record id that no longer exists.
- `fixture-has-rows` says the list itself is missing or cut short.

## What to do

First ask: **did this pull request change anything about how labels are made?**
(Catalog, selector or places code, under `modules/`.)

| What you see                                                                                            | What it means                                                  | What to do                                                                                                                                                                                                                                                                                   |
| ------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| (a) `label-mismatches` fails and the pull request **changed catalog, selector or places code**          | The new code produces different labels. The list is the review | Read the rows. Is every new label what we want? **Yes:** run the workflow with **base** set to this pull request's branch name, so the refreshed list lands on top of it (steps below). **No:** the code is wrong; ask a developer to fix it.                                                |
| (b) `label-mismatches` fails and the pull request **did not touch label code**, but data changed lately | The data changed, not the code. The list is out of date        | Run the **Re-seed golden labels** workflow with **base** `main` (steps below), check the pull request it opens, merge it, then bring the red pull request up to date (step 8). "Data changed lately" means: a new data image was built, records were re-expanded, or a record was edited.    |
| (c) `record-ids-resolve-in-expanded` fails                                                              | A record in the list was deleted or renamed                    | **Ask a developer.** The workflow does not swap ids. The developer edits the id list in `scripts/seed-catalog-golden-labels.xq` (replacement of the same kind, per the comments on each group of ids, or drops the id) on a branch, then runs the workflow with **base** set to that branch. |
| (d) `fixture-has-rows` fails                                                                            | The list file is missing or truncated                          | Not a data problem. Ask a developer.                                                                                                                                                                                                                                                         |

## The `base` setting

When you click **Run workflow** GitHub asks for **base**. It is the branch the
workflow starts from and the branch the new re-seed pull request is aimed at.

- **Default `main`.** Use it for row (b): the data changed, nothing else.
- **A branch name** when the list has to be refreshed on top of someone's work:
  row (a), where you type the branch of the pull request that changed label code
  (shown under the pull request title, for example `feat/my-label-change`); and
  after a developer has swapped or dropped an id in the seed script on a branch,
  where you type that branch.

The workflow builds the app from `base`, so labels reflect that branch's code.

## Run the Re-seed golden labels workflow

1. On GitHub open the repository, then **Actions**, then **Re-seed golden labels**.
2. Open the **Run workflow** drop-down. Set **base** as described above (`main`
   unless the table says otherwise). Click the green **Run workflow** button in
   the drop-down. It takes
   roughly as long as the normal CI image build, so allow the better part of an
   hour.
3. When it finishes it opens a pull request called
   `test(catalog): re-seed golden labels (run …)`. If no label moved it opens
   nothing and says so in the run summary.
4. Open that pull request. The description has the counts (changed, unchanged,
   added, removed) and a table `id | old | new` of every label that moved.
5. Check the **new** column against the record. Does the label read correctly
   for that manuscript, library and place? If a row looks wrong, do not merge.
   The data is wrong or the code is: ask a developer.
6. The automatic checks do not start by themselves on a pull request made by
   the workflow. On that pull request click **Close pull request**, then
   **Reopen pull request**, and they will run. This only applies when **base**
   was `main`; a re-seed pull request into another branch gets no checks of its
   own — the red pull request's checks cover it after step 7.
7. Merge it (**Merge pull request**, then **Confirm**).
8. Open the pull request that was red. Near the bottom, click **Update branch**.
   If there is no such button, click **Close pull request**, then **Reopen pull
   request**. Either way the checks now run again against the current `main`
   with the refreshed list. Clicking "Re-run" on the old failed checks does not
   work: it reuses the old state and will fail the same way. (If you used a
   branch name as **base** in row (a), the re-seed pull request merges into that
   branch, which updates the red pull request directly; the checks start by
   themselves, or close and reopen it once.)

If the workflow itself fails and the summary shows `REJECTED <id> | label is …`,
that record produced an empty label or a "No item" / "More than 1" notice, which
the list refuses to store. **Ask a developer**: they choose another record for
that id in `scripts/seed-catalog-golden-labels.xq` on a branch and run the
workflow again with **base** set to that branch. Labels such as
`No location record` are fine: they describe a real gap in the data and are
stored on purpose.

## Who approves

Any maintainer can approve and merge a re-seed pull request. When rows for
**manuscripts** moved, ask a cataloguer to look at the table as well; they will
spot a wrong place or library faster than anyone.

## When to expect a re-seed

- After every new data image (`betmas-data`): the weekly rebuild, and each push
  to `expanded` or `bibliography`.
- After the **titles-off** data image and after any re-assemble of the data.
  Expect a re-seed each time.
- After someone edits a record that is in the list.

For developers: the technical background and the local command are in
`test/CATALOG_ORACLE.md`.
