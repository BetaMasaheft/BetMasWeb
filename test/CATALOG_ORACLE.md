# Catalog parity oracle

`scripts/run-catalog-oracle.sh` runs `test/xqs/catalog-parity-oracle.xq` against
the configured eXist-db. The **eXist** workflow (`.github/workflows/exist.yml`)
runs the oracle in parallel with XQSuite and Cypress (REST on `:8080`).

- **Full** (push to `main`/`master`, or PRs that touch catalog / oracle inputs):
  chunked REST (`CATALOG_ORACLE_CHUNK=2000`) with per-chunk progress and a
  10‑minute per-chunk curl timeout — avoids a single silent multi‑tens‑of‑minutes
  zero-byte response. Scope is decided by `scripts/catalog-oracle-scope.sh`
  (hermetic: `test/catalog-oracle-scope.bats`).
- **Smoke** (other PRs): one request with `CATALOG_ORACLE_LIMIT=1500`
  (institutions-first, covers HP2 institutions plus a title sample).

Chunk planning (`catalog_oracle_chunk_plan`) and JSON merge are covered by
`test/gate-catalog-oracle-chunk.bats`.

Compose in this repo only publishes **`:8080`** (Jetty via the CI stack). CI
uploads `test/catalog-oracle-result.json` whenever that file exists (`if: always()`).

Script default is `artifact` vs `catalog` (Debake Arm A): titles from
`catalogs/labels.xml`, institutions from `catalogs/institutions.xml`, bibl
presence via the catalog path (no bibl bake). **Exist CI** still uses
`legacy`↔`catalog` because the Web CI image is `FROM betmas-data` (no labels
bake). Override locally with `CATALOG_BACKEND_A=artifact` when Path A bake is
present. Any pair via bindings is allowed. Case space: record IDs, text-part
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
