# nurl-db

`nurl-db` is a clean-room, Berkeley DB Java Edition-inspired embedded key/value store written in NURL.

It is not Oracle Berkeley DB and is not file-format compatible with Berkeley DB Java Edition. The legacy engine remains the default. `PageV2` now has a narrow limited-production candidate profile, but nurl-db is not a general-purpose production database and should not be used outside the documented profile.

## Status

Implemented:

- Embedded `Environment` and named `Database` handles
- Raw binary `Vec[u]` keys and values
- Append-only `.ndb` log files with magic/version/checksum validation
- Catalog replay and committed-data recovery
- Ordered in-memory byte-key index and cursors
- Transaction begin/put/delete/get/commit/abort with deterministic no-wait record locks
- Durable checkpoint snapshot records
- Conservative explicit log cleaning via `env_clean`
- String and integer binding helpers in `src/bind.nu`
- Same-process duplicate `env_open` protection for the same home directory
- Explicit storage engine selection in `EnvConfig`; the current legacy engine remains the default
- Experimental opt-in `PageV2` engine behind the same environment, database, transaction, cursor, and binding APIs
- Deterministic fault-injection tests for WAL, checkpoint, page I/O, manifest, lock cleanup, cleaner, close, and recovery boundaries
- Model-oracle, randomized operation, corruption-matrix, crash-safety, and soak harnesses for the `PageV2` hardening path
- Operational `PageV2` helpers for verify, close-required backup/restore, read-only salvage export, and stats/diagnostics
- Benchmark runner, compatibility policy, and release-gate documentation for the limited `PageV2` production candidate
- A 50x logical-case coverage gate with release evidence templates for limited-production recommendations
- A `PageV2` production profile guard that requires `Sync` durability, writes a package manifest, and holds an owner lock while the environment is open
- `PageV2` root-map checkpoints that flush dirty pages to `pages-v2.ndp` before publishing durable roots and the environment-wide page allocation frontier
- `PageV2` checkpoint preflight that refuses to publish a root map when structural catalog verification fails
- Multi-level `PageV2` leaf/internal B+tree pages with recursive recovery loading, tree-descent point lookup, copy-on-write point updates, no-split inserts, split propagation, delete collapse/root compression, conservative leaf/internal sibling merge/redistribution, snapshot cursors, overflow pages for large values, an environment-scoped page-id allocator primitive for named databases, checkpoint-published reusable free pages, tree/catalog structural verification helpers, and an explicit no-mergeable-sibling space policy verifier

Intentionally omitted for now:

- Berkeley DB Java Edition API or file-format compatibility
- Multi-process shared access; a production owner lock rejects a second process owner, but concurrent shared opens are still out of scope
- Background cleaner/checkpointer daemons
- Secondary indexes, duplicate databases, query language, object persistence annotations
- Replication, elections, network restore, HA, JTA, JCA, JMX
- Cleaner-driven record compaction, GB-scale claims, online backup, and default-engine promotion

## Layout

- `src/db.nu`: public umbrella import
- `src/fault.nu`: package-owned fault-injection vocabulary for tests
- `src/engine.nu`: storage engine selection helpers
- `src/env_registry.nu`: process-local live environment registry
- `src/env_lock.nu`: production owner-lock acquire/release helpers
- `src/manifest.nu`: production manifest payload, exact parsing, and dirty/clean markers
- `src/production_profile.nu`: PageV2 limited-production profile and runtime bounds
- `src/legacy_engine.nu`: legacy sorted-tree engine internals
- `src/page_engine.nu`: PageV2 engine boundary for database operations, checkpoint, cleaner, and writer gates
- `src/page_format.nu`: experimental v2 fixed-page encoder/decoder
- `src/page_alloc.nu`: page-id allocator primitive for v2 tree work
- `src/page_file.nu`: durable positional page-file helpers
- `src/page_cache.nu`: v2 page cache, dirty tracking, and read/write gate
- `src/page_btree_types.nu`: shared PageV2 B+tree records, state, result structs, and ownership helpers
- `src/page_btree_codec.nu`: leaf/internal payload codecs and ordered-entry helpers
- `src/page_overflow.nu`: overflow payload chunk encode/decode primitives
- `src/page_btree_read.nu`: read-path helpers shared by descent and cursor-facing code
- `src/page_btree_mutation.nu`: boundary module for COW mutation helpers
- `src/page_btree_delete.nu`: boundary module for delete/rebalance helpers
- `src/page_btree_verify.nu`: verification helpers shared by structural checks and overflow traversal
- `src/page_btree.nu`: v2 page-backed ordered index and structural verification helpers
- `src/page_cursor.nu`: snapshot cursor over the v2 page-backed index
- `src/page_catalog.nu`: v2 named database catalog and allocator/free-list state
- `src/page_checkpoint.nu`: root-map checkpoint compatibility and publish/load entry points
- `src/page_replay.nu`: v2 checkpoint-aware WAL replay entry points
- `src/page_catalog_verify.nu`: catalog structural and space-policy verification boundary
- `src/page_inspect.nu`: shared read-only durable inspection helpers for cleaner, verify, stats, backup, and salvage
- `src/verify.nu`: manifest/WAL/page-catalog verification reports
- `src/backup.nu`: close-required backup and restore helpers
- `src/salvage.nu`: read-only best-effort key/value export
- `src/stats.nu`: closed-home and live-environment diagnostics
- `src/env.nu`: public environment, database, transaction, checkpoint, and cleaner facade
- `src/txn_runtime.nu`: shared transaction close/cleanup helpers
- `src/log.nu`: `.ndb` log files, LSNs, scan/open/delete helpers
- `src/tree.nu`: sorted byte-key index
- `src/cursor.nu`: ordered cursor API
- `src/recovery.nu`: recovery inspection helpers
- `src/cleaner.nu`: conservative log utilization and file retirement
- `src/bind.nu`: string and integer convenience bindings
- `docs/production-v2.md`: current PageV2 guarantees, limits, and verification notes
- `docs/test-matrix.md`: current deterministic fault, randomized, corruption, crash, and soak gates
- `docs/benchmarks.md`: current benchmark command and local baseline
- `docs/compatibility.md`: package-owned manifest/WAL/page/checkpoint compatibility rules
- `docs/release-gates.md`: limited-production and default-engine candidate gates
- `docs/test-coverage-50x.md`: logical-case coverage profile, category floors, and release coverage command
- `docs/release-evidence-template.md`: evidence template for limited-production recommendations
- `docs/operations.md`: supported verify, backup, restore, salvage, stats, checkpoint, clean, and lock procedures
- `docs/troubleshooting.md`: operational error handling guide
- `tests/`: package-local deterministic tests
- `tests/run_common.sh`: shared shell runner setup for package-root and external-cwd test execution
- `tests/test_env.nu`, `tests/test_values.nu`, `tests/test_model.nu`, `tests/test_assert.nu`: shared test helpers for cleanup, configs, deterministic values, model checks, and assertions
- `tests/run_crash_safety.sh`: optional crash-safety worker harness
- `examples/`: small runnable NURL programs

## Usage

Import the umbrella module:

```nu
$ `nurl-db/src/db.nu`
```

Open an environment and database:

```nu
: EnvConfig cfg ( env_config_default `example.ndb.env` )
: !Environment NurlDbErr opened ( env_open cfg )
```

`env_config_default` uses the legacy storage engine. The experimental page-backed v2 engine is opt-in:

```nu
= . cfg engine @ StorageEngine { PageV2 }
: !Environment NurlDbErr opened ( env_open cfg )
```

The staged production profile is stricter. It must explicitly select `PageV2`, `Sync` durability, and `production`:

```nu
= . cfg engine @ StorageEngine { PageV2 }
= . cfg durability @ DurabilityPolicy { Sync }
= . cfg production T
: !Environment NurlDbErr opened ( env_open cfg )
```

That mode creates or validates `MANIFEST` and holds `owner.lock` under the environment home while the environment is open. Unsupported production combinations return `DbProductionProfile`; manifest mismatches return `DbManifestMismatch`. The current named profile is `page-v2-limited-production-2026-05`; it is limited to single-owner ordered KV workloads up to 10,000 records, 256-byte keys, and 4,096-byte values. Production write paths enforce those bounds and return `DbProductionProfile` when a put/delete would leave the supported profile.

See `examples/page_v2_basic.nu`, `examples/page_v2_recovery.nu`, and `docs/production-v2.md` for the current PageV2 boundary.

The raw storage API uses owned `Vec[u]` buffers:

```nu
: ( Vec u ) key ( bytes_from_str `hello` )
: ( Vec u ) value ( bytes_from_str `world` )
: !v NurlDbErr put_r ( database_put db key value )
```

The binding helpers allocate and free those buffers for common scalar cases:

```nu
: !v NurlDbErr put_r ( database_put_str db `hello` `world` )
: ?String got ( database_get_str db `hello` )
: !v NurlDbErr pi ( database_put_int db 2 200 )
: ?i iv ( database_get_int db 2 )
```

String getters return an owned `String`; call `string_free` when done. Raw getters return owned `Vec[u]`; call `vec_free [u]`. Handles must be closed or freed explicitly: `env_close`, `database_free`, `transaction_free`, and `cursor_free`. Free cursor, transaction, and database handles before closing their environment; `env_close` returns `DbHandleOpen` while child handles are still live.

For production PageV2 reads, prefer `database_get_checked` and `cursor_open_checked`. The older `database_get` and `cursor_open` APIs stay compatibility-friendly and can collapse storage errors into empty results; the checked variants return `NurlDbErr` for structural corruption or recovery-required state.

If `env_close` returns `DbIo`, the close did not complete and the `Environment` handle remains owned by the caller. Retry `env_close` after the transient failure clears; duplicate opens stay rejected until close succeeds. This includes log close failures and production owner-lock cleanup failures. If only the production manifest clean-marker write fails during close, or the environment is already marked recovery-required, nurl-db leaves the manifest dirty, releases the owner lock, and returns success so the next open runs the normal recovery path.

Integer bindings use an 8-byte big-endian encoding. Cursor order matches numeric order for non-negative integers encoded with these helpers. Negative integer ordering is not currently promised.

Only one live `Environment` may be open for a home directory inside the current process. A duplicate open returns `DbEnvOpen`; closing the first environment releases the process-local registry entry so a later reopen can proceed.

Production mode also creates an environment-owner lock directory. That lock is for single-owner exclusion only; it does not make multi-process shared access supported.

Explicit transactions close on storage append failure. If `transaction_put` or `transaction_delete` cannot write its log record, nurl-db releases that transaction's locks, clears its private write set, marks the transaction inactive, and returns the original error. Later calls on that transaction return `DbTxnClosed`. If a `PageV2` commit record is already visible in WAL but live tree application fails, `transaction_commit` returns `DbRecoveryRequired`; close the environment and reopen it so recovery can replay the committed record from the log. A recovery-required `env_close` completes normally once the log has closed, because recovery happens on the next open.

## Running

Build NURL first from the adjacent `nurl-repo/` checkout, then run package tests:

```sh
cd nurl-db
tests/run_tests.sh
```

The test runners use `tests/run_common.sh` to create a temporary import root containing symlinks for `stdlib` and `nurl-db`, because current NURL imports are resolved from compiler cwd. The same runner scripts are expected to work from the package root and from an external cwd such as `/tmp`. Run heavyweight gates serially; they share package-local build/import-root directories.

Examples can be compiled with the same import-root convention used by `tests/run_tests.sh`:

- `examples/basic.nu`
- `examples/scan.nu`
- `examples/recovery.nu`
- `examples/transaction.nu`
- `examples/verify.nu`
- `examples/backup_restore.nu`

## Maintenance Operations

`env_checkpoint env` writes a durable snapshot of the catalog, visible data, and next id counters. It refuses to run while record locks are held.

`env_clean env` writes a fresh checkpoint, syncs it, derives the checkpoint's log file from the checkpoint LSN, then deletes only lower-numbered log files. For `PageV2`, cleaning first runs catalog verification and recovery preflight through the same root-map/page-file/WAL path used by reopen. Cleaner stats include retained log files, page-file bytes, and checkpoint-published free/retired page counts. This is intentionally conservative: it reduces WAL space after log rotation and safely publishes reusable page ids without claiming record-level compaction yet.

`verify_home home` and `env_verify env` validate the manifest/WAL/page-catalog path and return a `VerifyReport`. `stats_home home` and `env_stats env` report WAL bytes, checkpoint age, page/catalog counters, cleaner eligibility, locks, handles, and recovery-required state.

`backup_home source target` is close-required: it refuses an open source, copies the manifest, page file, and WAL files, then verifies the target before returning success. `restore_home backup target` uses the same copy-and-verify path. `salvage_home home` is read-only and can export recoverable `PageCatalogKv` records from the normal recovery path or a WAL-only fallback when the page file is damaged.

See `docs/operations.md` and `docs/troubleshooting.md` for procedures and failure handling.

`tests/run_benchmarks.sh` records the current small-corpus benchmark baseline for put/get/update/delete/scan/transaction/checkpoint/recovery/verify/backup/restore. See `docs/benchmarks.md`.

`tests/run_coverage_matrix.sh` is the coverage entry point. Normal development uses the fast profile; a limited-production recommendation must use the release profile and capture its evidence lines:

```sh
NURL_DB_COVERAGE_PROFILE=release tests/run_coverage_matrix.sh
```

Passing that gate does not make `PageV2` the default engine.

## File Format

The on-disk formats are package-owned and versioned. Back up and verify before opening an environment with a newer package version; downgrades are unsupported unless a release explicitly says otherwise. See `docs/format.md`, `docs/page-format.md`, and `docs/compatibility.md`.
