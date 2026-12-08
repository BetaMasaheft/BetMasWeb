# Catalog label gates

## Routine gate: golden labels

Every PR and push is gated by a small pinned set of expected labels, not by
this oracle. `test/xqs/ts-catalog-golden-labels.xqm` runs in the existing
`xqsuite` job (one request per `ts-*.xqm`, including this file) and reads
`test/xqs/catalog-golden-labels.xml` (TEI namespace, like the lists the catalog
reads; `t:item` with `corresp` and `kind`).

Project staff: how to read a failure and refresh the pins from GitHub without a
local eXist (the **Re-seed golden labels** workflow) is in
[`docs/GOLDEN-LABELS.md`](../docs/GOLDEN-LABELS.md).

| `kind`        | Expected value is compared with                                       |
| ------------- | --------------------------------------------------------------------- |
| `record`      | `normalize-space(catalog:record-label(corresp))`                      |
| `institution` | `normalize-space(catalog:institutions("catalog")[@xml:id = corresp])` |

Neither resolver reads `title[@type="full"]`, so the gate survives the
titles-off expanded corpus. The set is stratified: listed `wd:` institution
settlements, LOC settlement refs, true data gaps (sentinel text is pinned on
purpose), cardinality corners, and a handful each of work / pers / place / ins /
nar / studies records plus institution list rows. Deleted ids are not in the
set: `record-label` is empty for them (deletion notices come from
`catalog:label`, not from a record label).

Three tests:

- `label-mismatches` returns every drifted row as `id | expected | actual`, so
  one failure shows all of them.
- `fixture-has-rows` guards a vacuous pass (fixture missing or truncated).
- `record-ids-resolve-in-expanded` reports ids that left the corpus as
  `corpus drift: …`, separately from label changes.

**What a failure means.** A mismatch row: either the label rules changed
(review the diff; if intended, re-seed) or the data changed (re-seed or swap the
id). A `corpus drift` row: the id is gone or renamed; swap the id. Never edit an
expected value by hand.

**Re-seed** from a stack whose corpus you trust, then hand-check every row
(no empty text, no `No item:`, no `More than 1`; sentinels only for deliberate
true-gap rows):

```sh
EXISTDB_SERVER=http://127.0.0.1:8082/exist EXISTDB_USER=admin EXISTDB_PASS= \
  xst execute -f scripts/seed-catalog-golden-labels.xq > test/xqs/catalog-golden-labels.xml
```

The id lists live in `scripts/seed-catalog-golden-labels.xq`. The script
refuses to emit an empty or `No item:` / `More than 1` label; fix by choosing a
different id. Upload to a running stack with
`xst upload test/xqs/catalog-golden-labels.xml /db/apps/BetMasWeb/test/xqs/`
(and the `.xqm`), then run `npm run test:xqsuite`.

CI builds its image `FROM betmas-data`, which can differ slightly from a local
stack: a row that differs there shows up on the first CI run and is re-seeded
then.

## Legacy walk: manual dispatch only

`scripts/run-catalog-oracle.sh` runs `test/xqs/catalog-parity-oracle.xq`
against the configured eXist-db. In the **eXist** workflow
(`.github/workflows/exist.yml`) the `oracle` job runs **only** on
`workflow_dispatch` (REST on `:8080`); PRs and pushes skip it and the `build`
aggregator treats `skipped` as OK (it still fails on `failure` / `cancelled`).
The legacy side depends on baked `type=full` titles, so this walk is scheduled
for removal after titles-off data ships.

- The dispatched run is the full chunked walk (`CATALOG_ORACLE_CHUNK=2000`,
  10‑minute per-chunk curl timeout), with per-chunk progress — avoids a single
  silent multi‑tens‑of‑minutes zero-byte response.
- For a smaller sample run locally, set `CATALOG_ORACLE_LIMIT` (single request,
  institutions-first, covers HP2 institutions plus a title sample).

Chunk planning (`catalog_oracle_chunk_plan`) and JSON merge are covered by
`test/gate-catalog-oracle-chunk.bats`.

Compose in this repo only publishes **`:8080`** (Jetty via the CI stack). CI
uploads `test/catalog-oracle-result.json` whenever that file exists (`if: always()`).

Script default is `artifact` vs `catalog` (Debake Arm A): titles from
`catalogs/labels.xml`, institutions from `catalogs/institutions.xml`, bibl
presence via the catalog path (no bibl bake). **Routine Exist CI** (PR/push) is
gated by the golden label set (`ts-catalog-golden-labels`), not this walk; the
legacy↔`catalog` chunked walk runs only on manual `workflow_dispatch`. Override
locally with `CATALOG_BACKEND_A=artifact` when Path A bake is present. Any pair
via bindings is allowed. Case space: record IDs, text-part
`title/@corresp` IDs, retired IDs, institution IDs (one-sided = mismatch), and
distinct `bm:` pointers in expanded. Both backend resolvers run independently
even when the backend names match. Chunk merge preserves `artifactReady`.

## Comparison mode

JSON field `comparisonMode` is `resolved-values+bibl-presence`:

| Kind           | Compared value                                                                                                                                                                                                                                                                                                                                                                                          |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `title`        | Normalized label string (`catalog:label`, or `labels.xml` map when backend is `artifact`)                                                                                                                                                                                                                                                                                                               |
| `institutions` | Institution label via maps built once per backend (`institutions.xml` when `artifact`; else `catalog:institutions`)                                                                                                                                                                                                                                                                                     |
| `bibliography` | Presence only: `"hit"` if `catalog:bibl` returns an entry with **non-empty** `b:citation`, else `""`. Full-entry `serialize()` equality is not used — EthioStudies vs lists markup/citation text may differ (Phase 4 D1). Shared rule: `oraclelib:bibl-presence` in `test/xqs/catalog-oracle-lib.xqm` (XQSuite: `ts-catalog-oracle.xqm`). Backend `artifact` uses the catalog bibl path (no bibl bake). |

The runner **always prints a summary** (and, when needed, a table of unreviewed
rows plus suggested Accept XML). Empty CI logs used to happen because the old
script `exit`ed on the gate check before printing.

| Condition                                                    | Default CI behaviour                                                                                   |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------ |
| `unreviewedCount` > 0                                        | **Warning** (`::warning::` annotations + log). Job stays green. Set `CATALOG_ORACLE_STRICT=1` to fail. |
| `invalidReviewedEntries` ≠ 0                                 | **Hard fail**                                                                                          |
| `triageValidationPassed` is false                            | **Hard fail**                                                                                          |
| `resolutionCallsA` or `resolutionCallsB` is 0                | **Hard fail** (vacuous compare)                                                                        |
| either backend is `artifact` and `artifactReady` is not true | **Hard fail** (empty/missing `labels.xml` would vacate the title arm)                                  |

Hermetic jq checks for that gate live in `test/gate-catalog-oracle.bats`.

## Reviewed Accepts

Reviewed differences belong in `test/catalog-reviewed-mismatches.xml` with a
`better`, `worse`, or `neutral` triage. Missing or invalid triage counts toward
`invalidReviewedEntries` and fails the gate.

Optional `@backendA` / `@backendB` **pin** the resolved values seen at Accept
time (for bibliography: `""` / `"hit"` presence tokens). When pins are present,
`oraclelib:review-covers` requires an exact match — an inverted or drifted diff
for the same `kind`+`key` becomes unreviewed again. Omit pins only when values
are unknown; prefer pinning for new Accepts.

Phase 5 carries nine `kind="institutions"` `neutral` rows (HP2 engineering
Accept on the live image, 2026-10-14; supersedes the Phase 3 seven), plus
title/bibl Accepts from the 2026-10-15 full-oracle pass and CI 2026-10-16
IHABook D2 rows; remove them if selectors or data are later aligned. Institution
labels are compared via maps built once per backend (not per id). Bindings:
`CATALOG_BACKEND_A` / `CATALOG_BACKEND_B`. Optional `CATALOG_ORACLE_LIMIT` for
sampled runs. Optional `CATALOG_ORACLE_CHUNK` (REST only) walks the case list in
windows of that size (`start` / `limit` query params) and merges JSON.

## Transport

| Context              | Transport     | Host                                                                                                        |
| -------------------- | ------------- | ----------------------------------------------------------------------------------------------------------- |
| **eXist CI**         | `rest` (curl) | `http://127.0.0.1:8080/exist` (only port published by `docker-compose.yml`)                                 |
| **Local default**    | `xst`         | `http://127.0.0.1:8082/exist` — fine for **small** binds; undici `headersTimeout` (~5 min) aborts long runs |
| **Local long/chunk** | `rest`        | Prefer `:8082` — required for full/chunked oracle; same as CI transport                                     |

Do **not** use `xst` for full or multi-chunk oracle walks.

```sh
# CI-shaped (REST on :8080) — curl timeout must stay under the workflow step budget
EXISTDB_SERVER=http://127.0.0.1:8080/exist \
EXISTDB_USER=admin EXISTDB_PASS= \
CATALOG_ORACLE_TRANSPORT=rest \
CATALOG_ORACLE_TIMEOUT=3300 \
CATALOG_BACKEND_A=artifact CATALOG_BACKEND_B=catalog \
npm run gate:catalog-oracle

# Local long REST when :8082 is published
EXISTDB_SERVER=http://127.0.0.1:8082/exist \
EXISTDB_USER=admin EXISTDB_PASS= \
CATALOG_ORACLE_TRANSPORT=rest \
CATALOG_ORACLE_TIMEOUT=14400 \
CATALOG_BACKEND_A=artifact CATALOG_BACKEND_B=catalog \
scripts/run-catalog-oracle.sh

# Freeze-era Arm A (legacy vs catalog)
CATALOG_BACKEND_A=legacy CATALOG_BACKEND_B=catalog \
scripts/run-catalog-oracle.sh
```
