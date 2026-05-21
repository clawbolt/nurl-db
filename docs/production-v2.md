# PageV2 Production Boundary

`PageV2` is an opt-in storage engine for nurl-db. It now has a narrow limited-production candidate profile, but it is not the default engine and it is not Berkeley DB or Berkeley DB Java Edition compatible.

The current limited profile is `page-v2-limited-production-2026-05`: `PageV2`, `Sync`, `EnvConfig.production = T`, single owner, ordered KV workloads up to 10,000 records, keys up to 256 bytes, and values up to 4,096 bytes. Production write paths enforce those record, key, and value bounds with `DbProductionProfile`. Anything outside that profile remains experimental.

## Current Guarantees

- `PageV2` uses the same public `Environment`, `Database`, `Transaction`, `Cursor`, and binding helpers as the legacy engine.
- `Sync` durability asks WAL append paths to sync before returning success. A committed transaction whose commit record was durably appended can be recovered from WAL replay.
- Transactional writes remain private until `transaction_commit`. `transaction_abort` and uncommitted transaction records are ignored during recovery.
- If appending the commit record fails, the transaction is marked closed, its private write set is discarded, and its locks are released without applying those writes to the visible tree.
- If the commit record append succeeds but the following sync fails, `transaction_commit` returns `DbDurabilityAmbiguous`: the transaction is closed and applied to the live tree because recovery can observe the commit record, but the caller did not receive a durable-success promise for a power-loss model.
- If the commit record is visible in WAL but applying the committed write set to the live `PageV2` tree fails, `transaction_commit` returns `DbRecoveryRequired`. The transaction is closed, locks are released, further mutating API calls are rejected, and the environment should be closed and reopened so WAL recovery becomes the authority. Once the log closes, `env_close` releases ownership and returns success even though the manifest remains dirty for the recovery open.
- If `env_close` fails while closing the log or releasing the production owner lock, the environment handle remains owned by the caller. The process-local registry and production owner lock are retained, so duplicate opens are still rejected and a later `env_close` retry can finish the release path.
- Recovery loads the newest valid v2 `page-checkpoint` record. Current version `4` checkpoints validate `pages-v2.ndp` roots instead of relying on entry snapshots, restore the environment-wide page allocation frontier and checkpoint-published free pages, restore pending transaction write sets at that boundary, and replay later WAL records.
- `PageV2` cleaning is explicit and file-granular. It writes a fresh checkpoint, validates the live catalog, replays the checkpoint/page-file/WAL path as a preflight, deletes only WAL files before the checkpoint file, and reports retained log files, page-file bytes, and free/retired page counts. A cleaner interruption can leave either the pre-clean or partially cleaned WAL file set; recovery must still reopen from the retained checkpoint boundary.
- Operational helpers now cover verification, close-required backup/restore, read-only salvage export, and stats. Backup refuses live/open sources and verifies the copied target before success. Salvage never mutates the source environment.
- Ordered cursor traversal works for supported key/value sizes through a snapshot cursor over the v2 page-backed tree. A live public cursor holds a read slot, so public `PageV2` commits fail with `DbLockConflict` rather than modifying page-cache state under that cursor.
- Point lookup descends the B+tree to the target leaf. `database_count` recursively counts leaf headers without decoding values, while cursor traversal remains snapshot-based for stable cursor semantics.
- The v2 tree now supports recursive multi-level leaf/internal pages, environment-wide page-id allocation across named databases, overflow pages for large values, reusable tree/catalog structural verifiers for page id duplication, cross-database page overlap, invalid child pointers, invalid overflow chains, separator ordering, leaf ordering, and cursor-visible ordering, plus a conservative no-mergeable-sibling space policy verifier.
- Environment ownership is single-process. A second live open for the same home is rejected inside the process.
- The staged production profile requires `PageV2` plus `Sync`, validates a package manifest, and holds an owner lock while the environment is open.
- Default engine selection remains `Legacy`. Promoting `PageV2` to default requires the separate default-engine candidate gates in `docs/release-gates.md`.

## Durability Modes

- `Sync`: strongest current mode. WAL appends sync before success. This is the only mode that should be used for crash-safety claims.
- `WriteNoSync`: records are appended but not forced through `fsync` on every write. Process restart may recover more than a power-loss model would guarantee.
- `NoSync`: fastest and weakest mode. It is useful for tests and experiments, not durable-commit promises.

Checkpoints always force a log sync because they publish a recovery boundary. Fault tests cover failed commit append, ambiguous commit sync, post-commit apply failure, failed checkpoint append/sync, manifest write failure, lock cleanup failure, cleaner retirement interruption, failed page writes/syncs, close failure, and corrupt-tail recovery.

`PageV2` checkpoints run catalog structural verification, flush dirty B+tree pages to `pages-v2.ndp`, then append a version `4` root-map checkpoint. The checkpoint payload publishes durable roots, the allocation frontier, and reusable page ids that were retired before the checkpoint boundary. A verification failure refuses to write the page file or append a checkpoint record. A root-map recovery failure in the referenced page file is treated as corruption, not repaired from snapshot data. Version `2` and `3` root maps remain readable only as compatibility bridges; version `2` derives the allocator frontier from per-database metadata and version `3` has no durable free-list payload.

## Production Profile Guard

`EnvConfig.production` is an explicit claim that the caller wants the staged production contract. In that mode `env_open` currently accepts only `StorageEngine { PageV2 }` with `DurabilityPolicy { Sync }`. Legacy, `WriteNoSync`, and `NoSync` production profiles fail with `DbProductionProfile`.

A production open first acquires `owner.lock` under the environment home, then creates or validates `MANIFEST`. The manifest records the package-owned production profile surface: engine, durability, page size, page file, log magic, and clean/dirty state. `env_open` marks the manifest `dirty`; successful `env_close` marks it `clean`. A mismatched or unreadable manifest fails with `DbManifestMismatch`.

The owner lock enforces single-owner exclusion. It is not a multi-process shared access protocol; readers and writers from separate processes remain unsupported.

## Isolation Model

The first v2 isolation model is deliberately conservative:

- no MVCC
- no reader/writer overlap during public page-cache writes
- deterministic no-wait record locks for transaction conflicts
- deterministic no-wait reader/writer conflicts while a snapshot cursor is live
- read-your-writes inside explicit transactions
- non-cursor transaction reads observe the latest committed visible tree state; they are not repeatable-read snapshots
- no full serializable claim yet

This is closer to a hardening milestone than a final concurrency design.

## Known Non-Goals

- no Berkeley DB API compatibility
- no Berkeley DB or JE file-format compatibility
- no HA, replication, elections, or network restore
- no multi-process shared access protocol
- no record-level cleaner or production space-amplification claim; current cleaning is conservative WAL-file retirement plus checkpoint-safe page-id reuse
- no performance claim for large or GB-scale databases
- no claim that the 50x coverage gate expands the supported profile or promotes `PageV2` to the default engine

## Verification

Operational entry points:

- `verify_home` / `env_verify`: manifest, WAL, durable page-catalog recovery, structural verification, and B+tree space-policy checks
- `stats_home` / `env_stats`: WAL, checkpoint, page, cleaner, lock, handle, and recovery-required counters
- `backup_home` / `restore_home`: close-required copy of manifest/page/log files plus target verification
- `salvage_home`: read-only best-effort export from durable recovery or WAL-only replay

Release and performance docs:

- `docs/benchmarks.md`: benchmark command, local baseline, and limited workload bounds
- `docs/compatibility.md`: manifest/WAL/page/checkpoint compatibility policy
- `docs/release-gates.md`: limited-production and default-engine candidate gates
- `docs/test-coverage-50x.md`: 50x logical-case coverage profile and category floors
- `docs/release-evidence-template.md`: evidence template for any limited-production recommendation

Fast deterministic checks live in `tests/run_tests.sh`. The v2 crash-safety slice is covered by:

- `tests/page_recovery_test.nu`
- `tests/page_file_recovery_test.nu`
- `tests/page_checkpoint_rootmap_test.nu`
- `tests/page_checkpoint_preflight_test.nu`
- `tests/page_recovery_corruption_test.nu`
- `tests/page_format_compat_test.nu`
- `tests/page_btree_multilevel_test.nu`
- `tests/page_btree_cow_update_test.nu`
- `tests/page_btree_cow_insert_delete_test.nu`
- `tests/page_btree_cow_delete_collapse_test.nu`
- `tests/page_btree_leaf_merge_test.nu`
- `tests/page_btree_leaf_redistribute_test.nu`
- `tests/page_btree_internal_rebalance_test.nu`
- `tests/page_btree_space_policy_test.nu`
- `tests/page_btree_cow_split_test.nu`
- `tests/page_btree_delete_test.nu`
- `tests/page_btree_overflow_test.nu`
- `tests/page_multi_database_test.nu`
- `tests/page_catalog_verify_test.nu`
- `tests/page_alloc_test.nu`
- `tests/page_freelist_checkpoint_test.nu`
- `tests/page_checkpoint_retention_test.nu`
- `tests/page_cleaner_test.nu`
- `tests/page_space_reuse_test.nu`
- `tests/page_log_archive_test.nu`
- `tests/page_close_failure_test.nu`
- `tests/page_lock_wait_test.nu`
- `tests/page_reader_stability_test.nu`
- `tests/page_cursor_stability_test.nu`
- `tests/page_txn_isolation_test.nu`
- `tests/page_txn_apply_failure_test.nu`
- `tests/page_txn_failure_test.nu`
- `tests/page_txn_sync_failure_test.nu`
- `tests/page_structural_verify_test.nu`
- `tests/page_wal_ordering_test.nu`
- `tests/fault_injection_test.nu`
- `tests/page_crash_matrix_test.nu`
- `tests/page_model_oracle_test.nu`
- `tests/page_randomized_ops_test.nu`
- `tests/page_corruption_matrix_test.nu`
- `tests/compatibility_policy_test.nu`
- `tests/default_engine_policy_test.nu`
- `tests/verify_test.nu`
- `tests/backup_restore_test.nu`
- `tests/salvage_test.nu`
- `tests/stats_test.nu`
- `tests/run_crash_safety.sh`
- `tests/run_soak.sh`

`tests/run_crash_safety.sh` is intentionally separate from the fast suite. It compiles `tests/crash_worker.nu` and runs a reproducible seed corpus to verify that durable committed data survives reopen while uncommitted writes stay absent. `tests/run_soak.sh` adds a configurable randomized model/worker loop for longer local or release-candidate runs. The current matrix is documented in `docs/test-matrix.md`.

Release-candidate evidence should be gathered through:

```sh
NURL_DB_COVERAGE_PROFILE=release tests/run_coverage_matrix.sh
```

That command is a release gate for the current limited profile only. It does not make `PageV2` a default-engine candidate.

The systemic refactor did not change this production boundary. It moved lifecycle, manifest/profile, engine dispatch, transaction cleanup, PageV2 storage helpers, durable inspection, and test-runner setup into named internal modules while preserving the same public APIs, file formats, limited-production profile, and release-gate requirements.
