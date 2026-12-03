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

| What you see                                                                                        | What it means                                                  | What to do                                                                                                                                                                                                                                                 |
| --------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `label-mismatches` fails and the pull request **changed catalog, selector or places code**          | The new code produces different labels. The list is the review | Read the rows. Is every new label what we want? **Yes:** refresh the list in the same pull request (ask a developer, or use the workflow below on this branch). **No:** the code is wrong; fix it.                                                         |
| `label-mismatches` fails and the pull request **did not touch label code**, but data changed lately | The data changed, not the code. The list is out of date        | Run the **Re-seed golden labels** workflow (steps below), check the pull request it opens, merge it, then re-run the red pull request's checks. "Data changed lately" means: a new data image was built, records were re-expanded, or a record was edited. |
| `record-ids-resolve-in-expanded` fails                                                              | A record in the list was deleted or renamed                    | The workflow does **not** swap ids for you. Pick a replacement record of the same kind (see the comment on each group of ids in `scripts/seed-catalog-golden-labels.xq`) or drop the id, then run the workflow.                                            |
| `fixture-has-rows` fails                                                                            | The list file is missing or truncated                          | Not a data problem. Hand it to a developer.                                                                                                                                                                                                                |

## Run the Re-seed golden labels workflow

1. On GitHub open the repository, then **Actions**, then **Re-seed golden labels**.
2. Click **Run workflow**. Leave **base** as `main` unless a developer tells you
   otherwise. It takes roughly as long as the normal CI image build, so allow
   the better part of an hour.
3. When it finishes it opens a pull request called
   `test(catalog): re-seed golden labels (run …)`. If no label moved it opens
   nothing and says so in the run summary.
4. Open that pull request. The description has the counts (changed, unchanged,
   added, removed) and a table `id | old | new` of every label that moved.
5. Check the **new** column against the record. Does the label read correctly
   for that manuscript, library and place? If a row looks wrong, do not merge.
   The data is wrong or the code is: tell a developer.
6. The automatic checks do not start by themselves on a pull request made by
   the workflow. Close and re-open it once and they will run.
7. Merge it, then re-run the checks of the pull request that was red.

If the workflow itself fails and the summary shows `REJECTED <id> | label is …`,
that record produced an empty label or a "No item" / "More than 1" notice, which
the list refuses to store. Choose another record for that id in
`scripts/seed-catalog-golden-labels.xq` and run again. Labels such as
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
