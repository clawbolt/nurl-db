# PageV2 Test Matrix

This matrix is the current release-gate surface for `PageV2` hardening. It is not a production endorsement by itself; it records the deterministic and randomized evidence expected before broader production claims.

## Commands

Fast deterministic suite:

```sh
tests/run_tests.sh
```

Crash/reopen seed corpus:

```sh
tests/run_crash_safety.sh
```

Short randomized soak:

```sh
tests/run_soak.sh
```

Coverage profile entry point:

```sh
tests/run_coverage_matrix.sh
NURL_DB_COVERAGE_PROFILE=extended tests/run_coverage_matrix.sh
NURL_DB_COVERAGE_PROFILE=release tests/run_coverage_matrix.sh
NURL_DB_COVERAGE_PROFILE=soak tests/run_coverage_matrix.sh
```

The coverage runner is the 50x gate. It uses ledger-backed case summaries from focused tests, runs crash/soak/benchmark phases by profile, and emits release floor lines defined in `docs/test-coverage-50x.md`.

`tests/refactor_contract_test.nu` is the systemic refactor guardrail. It checks the public umbrella import, legacy default engine policy, PageV2 production-profile rejection paths, explicit PageV2 production open, checkpoint, close, reopen, and committed value visibility. It should stay green before and after every refactor unit.

## Shared Test Infrastructure

The shell runners share setup through `tests/run_common.sh`. It owns repository path discovery, the import root layout, NURL compilation, runtime object lookup, and per-run build output locations.

NURL tests share small helpers rather than duplicating environment boilerplate:

- `tests/test_env.nu`: cleanup and PageV2 config helpers.
- `tests/test_values.nu`: deterministic key/value builders for ordered cases.
- `tests/test_model.nu`: reusable cursor/model checks.
- `tests/test_assert.nu`: concise assertion helpers for future migrations.

Helpers should remove setup noise only. Scenario names, case ids, ledger categories, seed/history tuples, and expected terminal classes should remain visible in each test file.

Run heavyweight gates serially in local release evidence. The runners share package-local build and import-root directories, so concurrent invocations can race while rebuilding generated artifacts.

The seed lists are reproducible:

```sh
NURL_DB_CRASH_SEEDS="17 42 99 123 2026" tests/run_crash_safety.sh
NURL_DB_SOAK_ITERATIONS=10 NURL_DB_SOAK_SEEDS="17 42 99 123 2026" tests/run_soak.sh
```

## Deterministic Fault Points

| Fault point | Current coverage |
| --- | --- |
| `wal-append` | `tests/fault_injection_test.nu`, `tests/page_txn_failure_test.nu` |
| `wal-sync` | `tests/page_txn_sync_failure_test.nu` |
| `page-write` | `tests/page_crash_matrix_test.nu` |
| `page-sync` | `tests/fault_injection_test.nu` |
| `checkpoint-append` | `tests/fault_injection_test.nu` |
| `checkpoint-sync` | `tests/fault_injection_test.nu` |
| `recovery-read` | `tests/page_recovery_corruption_test.nu` |
| `tail-truncate` | `tests/log_test.nu`, `tests/page_corruption_matrix_test.nu` |
| `close` | `tests/page_close_failure_test.nu` |
| `page-flush` | `tests/page_cache_test.nu` |
| `commit-apply` | `tests/page_txn_apply_failure_test.nu` |
| `cleaner-delete` | `tests/page_log_archive_test.nu` |
| `manifest-write` | `tests/fault_injection_test.nu` |
| `lock-cleanup` | `tests/fault_injection_test.nu` |
| `backup` | `tests/page_fault_matrix_test.nu` |

## Logical Correctness

- `tests/page_model_oracle_test.nu` compares `PageV2` public API behavior against a small in-memory ordered KV model across puts, deletes, committed transactions, aborted transactions, checkpoint, and reopen.
- `tests/page_randomized_ops_test.nu` runs deterministic seed-driven operation histories over put, delete, transaction commit/abort, checkpoint, clean, cursor scan, and reopen.
- `tests/page_history_matrix_test.nu` runs named logical histories for ascending inserts, descending inserts, replacement/delete churn, transaction commit/abort, checkpoint, clean, and reopen.
- `tests/page_model_profile_test.nu` locks down the shared coverage-profile floors used by matrix tests.
- `tests/engine_differential_test.nu` keeps overlapping legacy and `PageV2` semantics aligned while `PageV2` remains opt-in.

## Deterministic Matrices

- `tests/page_api_matrix_test.nu` covers public database API paths across named databases, replacement, delete, checkpoint, and reopen.
- `tests/page_btree_shape_matrix_test.nu` covers multi-level B+tree shape, update, delete, overflow, count, and structural verify cases.
- `tests/page_cursor_matrix_test.nu` covers empty, first/next/prev/seek, and checkpoint cursor cases.
- `tests/page_txn_matrix_test.nu` covers read-your-writes, pre-commit visibility, lock conflict, cross-database writes, commit, and abort cases.

## Fault And Durability Matrices

- `tests/page_fault_matrix_test.nu` covers WAL append/sync, commit apply, checkpoint append/sync, page write/sync, and backup interruption with post-fault reopen assertions where applicable.
- `tests/page_durability_class_matrix_test.nu` covers the expected terminal classes: committed-visible, no durable change, durability ambiguous, recovery required, lock conflict, recoverable tail, and hard corruption.

## Corruption Classes

`tests/page_corruption_matrix_test.nu` classifies the first corruption gates:

- appended partial WAL tail: recoverable by truncating to the last valid record
- corrupted WAL record: hard checksum or format failure
- corrupted root page: hard page-format failure
- mismatched production manifest: `DbManifestMismatch`

The operational corruption matrix adds damaged backup manifests, missing page files, and read-only salvage checks so recovery tooling has classification evidence beyond open-time failures.

## Operations And Recovery Tools

- `tests/page_ops_matrix_test.nu` covers live and closed stats/verify, backup, restore, and salvage over a clean production-profile environment.
- `tests/page_backup_corruption_test.nu` covers backup rejection while open, restore target collision, corrupted backup manifest classification, and source readability after a failed restore.
- `tests/page_salvage_matrix_test.nu` covers missing page-file detection by verify/stats, read-only salvage export from WAL, and source immutability after salvage.

## Scale And Boundary Matrices

- `tests/page_scale_matrix_test.nu` exercises a larger production-profile corpus through insert, point-get, scan, update, delete, checkpoint, clean, verify, backup, restore, and reopen.
- `tests/page_boundary_values_test.nu` covers empty key, max key, max value, transaction max value, delete at boundary, and over-limit rejection cases.
- `tests/run_benchmarks.sh` supports `NURL_DB_BENCH_VALUE_CASES` so release evidence can run the benchmark worker across multiple value-size cases without changing the worker.

## Crash And Soak Gates

`tests/crash_worker.nu` accepts a numeric seed and returns a nonzero exit code if durable committed data is missing or uncommitted transaction data appears after reopen. `tests/run_crash_safety.sh` runs the default seed corpus and prints each seed before execution.

`tests/page_crash_history_worker.nu` adds named replay histories for durable/pending state, transaction/checkpoint state, clean-heavy log retention, and multi-database root-map ownership. `tests/page_replay_corpus_test.nu` runs a fast deterministic subset and records crash-category case counts through the shared ledger.

`tests/run_soak.sh` compiles the randomized model test, simple crash worker, and crash-history worker once, then runs them across a configurable iteration count and seed corpus. The default is intentionally short enough for local use; release candidates should raise `NURL_DB_SOAK_ITERATIONS` and keep any failing seed/history tuple in the command output.

`tests/run_soak.sh` also honors `NURL_DB_COVERAGE_PROFILE`. `extended` keeps the run short, `release` uses the curated seed/history files, and `soak` is the default standalone profile for longer local stress.

Curated corpus files:

- `tests/corpus/pagev2-seeds.txt`
- `tests/corpus/pagev2-histories.txt`

## Release Evidence

For a limited-production recommendation, attach a completed `docs/release-evidence-template.md` with:

- the final `coverage-floor` and `coverage-evidence` lines from release mode
- exact crash and soak seed/history inputs
- benchmark value cases and corpus sizes
- known coverage holes and whether they block limited production, default promotion, or a broader future profile
