# PageV2 Production Boundary

`PageV2` is an experimental, opt-in storage engine for nurl-db. It is the path toward a production-grade embedded ordered key/value store, but it is not the default engine and it is not Berkeley DB or Berkeley DB Java Edition compatible.

## Current Guarantees

- `PageV2` uses the same public `Environment`, `Database`, `Transaction`, `Cursor`, and binding helpers as the legacy engine.
- `Sync` durability asks WAL append paths to sync before returning success. A committed transaction whose commit record was durably appended can be recovered from WAL replay.
- Transactional writes remain private until `transaction_commit`. `transaction_abort` and uncommitted transaction records are ignored during recovery.
- Recovery loads the newest valid v2 `page-checkpoint` record, restores pending transaction write sets at that boundary, and replays later WAL records.
- Ordered cursor traversal works for supported key/value sizes through a snapshot cursor over the v2 page-backed tree.
- Environment ownership is single-process. A second live open for the same home is rejected inside the process.

## Durability Modes

- `Sync`: strongest current mode. WAL appends sync before success. This is the only mode that should be used for crash-safety claims.
- `WriteNoSync`: records are appended but not forced through `fsync` on every write. Process restart may recover more than a power-loss model would guarantee.
- `NoSync`: fastest and weakest mode. It is useful for tests and experiments, not durable-commit promises.

Checkpoints always force a log sync because they publish a recovery boundary. Fault tests cover failed commit append, failed checkpoint append, and failed page writes.

## Isolation Model

The first v2 isolation model is deliberately conservative:

- no MVCC
- no reader/writer overlap during page-cache writes
- deterministic no-wait record locks for transaction conflicts
- read-your-writes inside explicit transactions
- no full serializable claim yet

This is closer to a hardening milestone than a final concurrency design.

## Known Non-Goals

- no Berkeley DB API compatibility
- no Berkeley DB or JE file-format compatibility
- no HA, replication, elections, or network restore
- no multi-process lock-file protocol yet
- no page reuse, freelist, overflow pages, merge/rebalance, or record-level cleaner
- no performance claim for large databases

## Verification

Fast deterministic checks live in `tests/run_tests.sh`. The v2 crash-safety slice is covered by:

- `tests/page_recovery_test.nu`
- `tests/page_wal_ordering_test.nu`
- `tests/fault_injection_test.nu`
- `tests/page_crash_matrix_test.nu`
- `tests/run_crash_safety.sh`

`tests/run_crash_safety.sh` is intentionally separate from the fast suite. It compiles `tests/crash_worker.nu` and runs the worker repeatedly to verify that durable committed data survives reopen while uncommitted writes stay absent.
