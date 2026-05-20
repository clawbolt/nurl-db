# PageV2 50x Test Coverage

This document defines the PageV2 50x coverage gate. The gate is about logical scenario cases, not test-file count.

## Profiles

| Profile | Purpose |
| --- | --- |
| `fast` | Default developer feedback. Runs deterministic tests and reports ledger-backed cases where available. |
| `extended` | Adds crash-safety and short soak coverage. |
| `soak` | Emphasizes replayable random and crash histories. |
| `release` | Runs all coverage phases and must satisfy the 50x total and category floors before release evidence can cite it. |

## Case Definition

A counted case must have:

- a reproducible case id or profile/seed/history tuple
- an expected terminal class
- at least one meaningful assertion over durable state, visible state, error class, or operational output

Cases are grouped into these categories: logical model, deterministic API/B+tree/transaction, durability fault, crash/replay, corruption/recovery, operations/scale, and regression corpus.

## Initial Floor

The current suite has 84 `*_test.nu` files. Until the ledger can compute a richer measured baseline, the release profile uses a conservative floor:

```text
84 * 50 = 4200 logical cases
```

The release profile must also satisfy category floors. This prevents easy put/get loops from filling the headline number while leaving crash, corruption, cleaner, or operations coverage thin.

## Runner

Use `tests/run_coverage_matrix.sh` as the coverage entry point. It uses `NURL_DB_COVERAGE_PROFILE` to choose `fast`, `extended`, `soak`, or `release`.

The runner is intentionally staged. Early implementation units add the ledger and profile plumbing; later units expand the actual matrix families until the release profile satisfies the documented floor.

## Logical History Coverage

The logical coverage layer uses a small ordered-map oracle plus named history matrices. It now covers the existing fixed oracle, seeded randomized operations, and explicit histories for ascending inserts, descending inserts, replacement/delete churn, transaction commit/abort, checkpoint, clean, and reopen. Later units add deterministic B+tree/cursor/transaction matrices and fault/corruption categories.

## Deterministic Matrix Coverage

The deterministic layer covers public API behavior, B+tree structural shapes, cursor movement, and transaction semantics. These tests count under the deterministic category in the case ledger and are intentionally separate from random histories so failures are easy to localize.

## Fault Classification Coverage

The fault layer now has two matrix families. `tests/page_fault_matrix_test.nu` exercises concrete durable-boundary fault points such as WAL append/sync, checkpoint append/sync, page write/sync, and backup interruption, then reopens when state could have crossed a durability boundary. `tests/page_durability_class_matrix_test.nu` groups the same risk surface by terminal class: committed-visible, no durable change, durability ambiguous, recovery required, lock conflict, recoverable tail, and hard corruption.

These cases count under the fault category. A case only counts when it asserts both the error class and the durable or visible state that follows.

## Crash And Replay Corpus

The crash/replay layer uses `tests/page_crash_histories.nu` as the shared history definition and `tests/page_crash_history_worker.nu` as the scriptable worker. The curated corpus lives in `tests/corpus/pagev2-seeds.txt` and `tests/corpus/pagev2-histories.txt`.

`tests/page_replay_corpus_test.nu` runs a small deterministic subset in the fast suite and records crash-category cases. `tests/run_crash_safety.sh` and `tests/run_soak.sh` run the same histories across profile-selected seeds so a failing release run can be replayed by seed and history id.

## Operations And Corruption Coverage

The operations layer has a dedicated happy-path matrix for `env_stats`, `env_verify`, `verify_home`, `stats_home`, `backup_home`, `restore_home`, and `salvage_home`. Corruption-focused operational tests cover open-source backup rejection, restore target collision, corrupted backup manifest classification, missing page-file verify/stats failure, salvage export, and read-only salvage behavior.

These cases count under the operations and corruption categories, depending on whether the assertion is about an operator command succeeding or a damaged state being classified correctly.

## Scale And Boundary Coverage

The scale layer adds `tests/page_scale_matrix_test.nu`, which runs a larger correctness corpus through insert, point-get, ordered scan, update, delete, checkpoint, clean, verify, backup, restore, and reopen. `tests/page_boundary_values_test.nu` covers minimum/maximum key and value sizes plus production-profile rejection paths.

`tests/run_benchmarks.sh` remains the benchmark evidence command and supports `NURL_DB_BENCH_VALUE_CASES` for running the same corpus across multiple value sizes.
