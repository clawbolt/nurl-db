# nurl-db Architecture

nurl-db is a clean-room, JE-style embedded key/value store experiment written in NURL. It is not Berkeley DB Java Edition compatible, and it does not use Oracle source code, file formats, or tests.

All paths in this package assume the workspace root contains both `nurl-repo/` and `nurl-db/`. Until NURL package imports become file-relative or package-relative, tests and examples should be launched through scripts that create a temporary import root containing `stdlib -> nurl-repo/stdlib` and `nurl-db -> nurl-db`, then invoke `nurl-repo/build/nurlc` from that import root.

The first package layer contains only shared vocabulary:

- `src/errors.nu`: package-owned error enum and messages
- `src/fault.nu`: package-owned fault-injection vocabulary for deterministic tests
- `src/config.nu`: environment configuration, durability policy names, and storage engine selector
- `src/engine.nu`: small helpers for dispatching by selected storage engine
- `src/env_lock.nu`: documented owner-lock boundary for production single-owner exclusion
- `src/manifest.nu`: documented manifest boundary for production profile compatibility checks
- `src/page_engine.nu`: entry points for the opt-in experimental v2 page engine
- `src/page_format.nu`: experimental v2 fixed-page format, validation, and checksum helpers
- `src/page_alloc.nu`: page-id allocator primitive used by the v2 B+tree work
- `src/page_file.nu`: durable positional page-file helpers for the v2 engine
- `src/page_cache.nu`: v2 in-process page cache, dirty tracking, and multiple-readers-or-one-writer gate
- `src/page_btree.nu`: v2 page-backed ordered index over leaf/internal page payloads plus structural verification helpers
- `src/page_cursor.nu`: snapshot cursor over the v2 page-backed index
- `src/page_catalog.nu`: v2 named database catalog and versioned checkpoint payload
- `src/page_recovery.nu`: v2 checkpoint-first, commit-aware WAL replay
- `src/format.nu`: versioned log record header, payload helpers, checksum, encode/decode
- `src/db.nu`: public umbrella import

The storage layers planned after the first scaffold were log manager, environment catalog, in-memory B+tree, transactions, checkpoint/recovery, cleaner, and bindings. The next production-oriented path adds an explicit storage engine selector so a page-backed v2 engine can be built beside the current implementation.

The current storage layer adds:

- `src/log.nu`: append-only `.ndb` log files, hex file naming, LSN allocation, rotation, and deterministic log scanning
- `src/env.nu`: environment handles, named database catalog replay, and database create/open records
- `src/tree.nu`: an in-memory sorted byte-key index backed by owned key/value copies
- `src/cursor.nu`: ordered cursor movement over the visible database tree
- `src/recovery.nu`: recovery inspection helpers for log/checkpoint state
- `src/cleaner.nu`: explicit checkpoint-based log utilization and safe file retirement
- `src/bind.nu`: convenience string and integer bindings layered over raw byte buffers

`EnvConfig.engine` defaults to `StorageEngine { Legacy }`, which preserves the current sorted in-memory tree engine. `StorageEngine { PageV2 }` is an explicit experimental opt-in. It opens through the same public environment, database, transaction, cursor, and binding APIs, but keeps separate v2 catalog/recovery state internally instead of silently falling back to the legacy engine.

`EnvConfig.production` is a staged production-contract flag. When true, `env_open` accepts only `PageV2` with `Sync` durability, acquires an owner lock, and validates or creates the environment `MANIFEST` before opening mutable storage files. The manifest and lock module boundary files exist separately, but their runtime helpers currently live in `src/env.nu` to stay under NURL's current import-graph lexer limit.

The first v2 storage primitives are deliberately below the B+tree layer. `page_format.nu` defines fixed-size page encoding for leaf and internal pages with independent magic/version/type/page-id/LSN/checksum validation. `page_file.nu` stores page id `N` at byte offset `N * page_size` inside `pages-v2.ndp`, using durable positional reads, writes, sync, truncate, close, and existing-file recovery opens.

`page_cache.nu` owns cloned page images, pin counts, dirty/clean state, and a conservative read/write gate. Multiple readers can coexist, but a writer requires exclusive access; readers are rejected while a writer is active. Dirty pages flush through `page_file.nu` and are marked clean only after page writes and file sync succeed. Failed writes, syncs, or page-format validation errors leave pages dirty so a later checkpoint path cannot accidentally publish unflushed state.

`page_btree.nu` stores leaf/internal/overflow page payloads in `PageCache`, keeps a root page id, supports put/get/delete, recursive multi-level internal pages, large values through overflow chains, recursive page-file recovery loading, and ordered cursor snapshots through `page_cursor.nu`. Named databases inside one `PageCatalog` share an environment-scoped page allocator, so their roots, internal pages, leaves, and overflow chains occupy one non-overlapping page-id space in `pages-v2.ndp`. Tree-level verification checks page ids, overflow chains, internal separators, child subtree height consistency, leaf ordering, and cursor-visible key order; catalog-level verification extends that page-id uniqueness check across all named databases and ensures free/retired page ids do not overlap reachable pages. Existing-key updates, new-key inserts that fit the target leaf, new-key inserts that split leaf/internal pages, non-empty deletes, empty-leaf collapse, root-only single-child compression, adjacent leaf/internal merge when two siblings fit in one page, and adjacent leaf/internal redistribution when they do not now use copy-on-write paths from the changed leaf back to the root, retiring only replaced pages and old overflow chains after the new root is published. The explicit B+tree space policy is conservative: `page_btree_verify_space_policy` rejects adjacent siblings under the same parent when they can still be merged into one page. This proves multi-level page structure, split propagation, large-value recovery semantics, checkpoint-safe page reuse, partial incremental write behavior, and a first measurable utilization invariant without claiming final Berkeley DB-style cleaner compaction or production performance behavior.

`page_catalog.nu` and `page_recovery.nu` connect the v2 structures to the existing WAL. V2 uses a distinct `page-checkpoint` log record whose payload begins with `NCP2`. Version `1` is the historical snapshot-assisted payload. Version `4` flushes dirty pages first, then publishes page-file identity, the environment page allocation frontier, checkpoint-safe reusable page ids, and per-database root/next-page metadata without entry snapshots. Checkpoint publication runs catalog structural verification before opening or writing the page file, so broken roots, invalid overflow chains, duplicate reachable page ids, and free-list overlap cannot become a new recovery boundary. Recovery loads the newest valid v2 checkpoint, validates referenced page-file roots, rebuilds any transaction write sets that were still pending at that boundary, then replays later WAL records. Transactional records remain private until a commit record is seen; uncommitted and aborted write sets are discarded.

The public API dispatcher now routes `PageV2` database operations to `PageCatalog` and page-backed B+trees while keeping handle ownership rules unchanged. `transaction_put` and `transaction_delete` still append WAL records and keep writes private; `transaction_commit` acquires the affected `PageV2` writer gates before appending the commit record, then applies the committed write set to the selected engine. If a snapshot cursor holds a read slot, commit fails with `DbLockConflict` before the commit record is written, so the uncommitted write records remain invisible to recovery. If a commit record is already visible in WAL but live tree application fails, the environment is marked recovery-required so later mutating APIs fail with `DbRecoveryRequired` until the owner closes and reopens through WAL recovery. `cursor_open` creates a v2 snapshot cursor over the page-backed tree when the database belongs to a `PageV2` environment, and the legacy sorted-tree cursor remains the default for legacy environments.

Fault injection is disabled by default and exists only for deterministic verification. The fault vocabulary is package-owned in `src/fault.nu`, while the current implementation state lives in the always-loaded error module to stay below NURL's import-graph lexer limit. WAL append/sync, post-commit apply, checkpoint append, page write/sync, tail truncate, recovery read, and close hooks can be armed by tests to force one boundary failure and then automatically reset.

The user-facing v2 boundary is documented in `docs/production-v2.md`. That document is the source of truth for current durability modes, isolation limits, non-goals, and verification commands.

Environment ownership is always guarded inside one process. `env_open` registers the configured home path before opening the log, rejects a second live handle for the same home with `DbEnvOpen`, and unregisters only after `env_close` succeeds. This prevents duplicate in-process log handles from allocating the same next LSN. Production mode adds a home-local `owner.lock` directory that rejects a second process owner; it is still single-owner exclusion, not multi-process shared access.

Log scanning accepts incomplete records only at the physical tail of the latest log file, and `log_open` truncates that tail before the next append. Complete records with invalid magic, unsupported versions, bad record types, length mismatches, or checksum mismatches fail the scan with a package error. Because cleaning can remove older log files, `log_open` resumes appends at the highest existing hex log file id rather than assuming file ids are contiguous. `LogScanResult` also carries per-record file ids, encoded record lengths, and per-file sizes so recovery and cleaner maintenance can make checkpoint-boundary decisions from the same scan that decoded the records.

Database `put`, `get`, and `delete` are currently autocommit operations. Writes append package-owned put/delete records to the log, then update the in-memory tree. Reopening an environment replays catalog and data records to rebuild visible state. The tree module is intentionally a small sorted-index slice first; replacing its internals with a real high-fanout B+tree should not change the public database or cursor API.

Transactions use deterministic no-wait record locks keyed by database id and byte key. Transactional put/delete records are written with a nonzero transaction id, remain private in the transaction write set, and become globally visible only after the commit record is appended. Abort and uncommitted records are ignored during replay. Autocommit database operations are layered over begin/write/commit.

Storage append failure during an explicit transaction is fatal to that transaction. `transaction_put` and `transaction_delete` acquire a record lock before writing the log record; if the append fails, nurl-db releases all locks held by the transaction, clears the private write set, marks the transaction inactive, and returns the original storage error. `transaction_commit` follows the same cleanup rule if appending the commit record fails: the writes are not applied to the visible tree, the transaction becomes closed, and later transactions can acquire the same record locks. If the commit record append succeeds but the following sync fails, the error is classified as `DbDurabilityAmbiguous`; the transaction is closed and applied to the visible tree because normal recovery can see the commit record, but callers did not receive a durable-success promise. If live apply fails after the commit record is visible, the error is classified as `DbRecoveryRequired`; the transaction is closed, locks are released, and the environment refuses further mutating work so recovery can replay the committed record from WAL. Any earlier uncommitted records for a transaction without a commit record remain harmless because replay ignores transactions without a commit record.

Checkpoints are durable snapshot records. A checkpoint captures the current catalog, visible tree contents, and next id counters; environment open restores the newest checkpoint snapshot first, then replays only later records. Checkpoint creation is rejected while write locks exist so no transaction can commit after the checkpoint with pre-checkpoint write records that would otherwise be skipped. Checkpoint writes force a log sync even when normal write durability is `NoSync`, because checkpoints are recovery and cleaner safety boundaries.

Cleaning is explicit and conservative. `env_clean` first writes a fresh checkpoint, then `cleaner_retire_before_checkpoint_lsn` derives the checkpoint file from scan metadata before deleting only lower-numbered files. Files at or after the checkpoint file are retained, even if they contain some older records, so the first cleaner is file-granular rather than record-granular. `cleaner_file_utilization_home` reports live/obsolete bytes using that same scan-backed rule.

The public API is byte-first. `database_get`, `cursor_key`, and `cursor_value` return owned `Vec[u]` copies that callers must free. `database_get_str` and `transaction_get_str` return owned `String` values. Environment handles are closed with `env_close`; database, transaction, and cursor handles are freed with `database_free`, `transaction_free`, and `cursor_free`. Environment state owns the underlying catalog, trees, locks, and log, so child handles are registered against their parent environment. `env_close` returns `DbHandleOpen` while any database, transaction, or cursor handle is still live, preventing environment memory from being freed out from under child handles.

Bindings are intentionally shallow. String helpers encode NUL-terminated NURL strings as bytes and decode stored bytes back into owned strings. Integer helpers encode NURL `i` values as 8-byte big-endian buffers; this preserves cursor ordering for non-negative integers encoded by the helper, but negative ordering is not a supported guarantee yet. Raw `Vec[u]` APIs remain the source of truth.
