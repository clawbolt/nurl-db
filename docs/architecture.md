# nurl-db Architecture

nurl-db is a clean-room, JE-style embedded key/value store experiment written in NURL. It is not Berkeley DB Java Edition compatible, and it does not use Oracle source code, file formats, or tests.

All paths in this package assume the workspace root contains both `nurl-repo/` and `nurl-db/`. Until NURL package imports become file-relative or package-relative, tests and examples should be launched through scripts that create a temporary import root containing `stdlib -> nurl-repo/stdlib` and `nurl-db -> nurl-db`, then invoke `nurl-repo/build/nurlc` from that import root.

The first package layer contains only shared vocabulary:

- `src/errors.nu`: package-owned error enum and messages
- `src/fault.nu`: package-owned fault-injection vocabulary for deterministic tests
- `src/config.nu`: environment configuration, durability policy names, and storage engine selector
- `src/engine.nu`: small helpers for dispatching by selected storage engine
- `src/env_registry.nu`: process-local live environment registry
- `src/env_lock.nu`: production owner-lock acquire/release helpers
- `src/manifest.nu`: production manifest payload, exact parsing, dirty/clean markers, and compatibility checks
- `src/production_profile.nu`: PageV2 limited-production profile and runtime bounds
- `src/legacy_engine.nu`: legacy sorted-tree catalog/store helpers and data operations
- `src/page_engine.nu`: PageV2 internal boundary for database operations, checkpoint, cleaner, and writer gates
- `src/page_format.nu`: experimental v2 fixed-page format, validation, and checksum helpers
- `src/page_alloc.nu`: page-id allocator primitive used by the v2 B+tree work
- `src/page_file.nu`: durable positional page-file helpers for the v2 engine
- `src/page_cache.nu`: v2 in-process page cache, dirty tracking, and multiple-readers-or-one-writer gate
- `src/page_btree_types.nu`: shared PageV2 B+tree records, state, COW result structs, and ownership helpers
- `src/page_btree_codec.nu`: leaf/internal payload codecs and ordered-entry helpers
- `src/page_overflow.nu`: overflow payload chunk encode/decode primitives
- `src/page_btree_read.nu`: read-path helpers shared by tree descent
- `src/page_btree_mutation.nu`: boundary module for COW mutation helpers
- `src/page_btree_delete.nu`: boundary module for delete/rebalance helpers
- `src/page_btree_verify.nu`: verification helpers shared by structural checks and overflow traversal
- `src/page_btree.nu`: PageV2 B+tree facade and COW orchestration over leaf/internal page payloads
- `src/page_cursor.nu`: snapshot cursor over the v2 page-backed index
- `src/page_catalog.nu`: v2 named database catalog plus allocator/free-list state
- `src/page_checkpoint.nu`: root-map checkpoint publish/load compatibility boundary
- `src/page_replay.nu`: v2 checkpoint-first, commit-aware WAL replay boundary
- `src/page_catalog_verify.nu`: catalog structural and space-policy verification boundary
- `src/page_inspect.nu`: read-only durable inspection path shared by verify, stats, backup, salvage, and cleaner
- `src/page_cleaner.nu`: v2 cleaner preflight and file-granular WAL retirement wrapper
- `src/txn_runtime.nu`: shared transaction close/cleanup helpers and write-set lifecycle operations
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

`EnvConfig.production` is a staged production-contract flag. When true, `env_open` accepts only `PageV2` with `Sync` durability, acquires an owner lock, and validates or creates the environment `MANIFEST` before opening mutable storage files. `src/env_registry.nu`, `src/env_lock.nu`, `src/manifest.nu`, and `src/production_profile.nu` now own those lifecycle/profile facts, while `src/env.nu` orchestrates public open and close behavior.

The limited production profile is an executable bound, not just documentation. `PageV2` production writes reject keys larger than 256 bytes, values larger than 4,096 bytes, and inserts that would exceed 10,000 visible records with `DbProductionProfile`; non-production `PageV2` remains the experimental escape hatch for broader tests.

The first v2 storage primitives are deliberately below the B+tree layer. `page_format.nu` defines fixed-size page encoding for leaf and internal pages with independent magic/version/type/page-id/LSN/checksum validation. `page_file.nu` stores page id `N` at byte offset `N * page_size` inside `pages-v2.ndp`, using durable positional reads, writes, sync, truncate, close, and existing-file recovery opens.

`page_cache.nu` owns cloned page images, pin counts, dirty/clean state, and a conservative read/write gate. Multiple readers can coexist, but a writer requires exclusive access; readers are rejected while a writer is active. Dirty pages flush through `page_file.nu` and are marked clean only after page writes and file sync succeed. Failed writes, syncs, or page-format validation errors leave pages dirty so a later checkpoint path cannot accidentally publish unflushed state.

`page_btree.nu` stores leaf/internal/overflow page payloads in `PageCache`, keeps a root page id, supports put/get/delete, recursive multi-level internal pages, large values through overflow chains, recursive page-file recovery loading, and ordered cursor snapshots through `page_cursor.nu`. The behavior-preserving refactor split stable payload and type responsibilities into `page_btree_types.nu`, `page_btree_codec.nu`, `page_overflow.nu`, `page_btree_read.nu`, and `page_btree_verify.nu`; the mutually recursive COW split/delete orchestration remains in `page_btree.nu` until a later mechanical extraction can move it with lower risk. Named databases inside one `PageCatalog` share an environment-scoped page allocator, so their roots, internal pages, leaves, and overflow chains occupy one non-overlapping page-id space in `pages-v2.ndp`. Tree-level verification checks page ids, overflow chains, internal separators, child subtree height consistency, leaf ordering, and cursor-visible key order; catalog-level verification extends that page-id uniqueness check across all named databases and ensures free/retired page ids do not overlap reachable pages. Existing-key updates, new-key inserts that fit the target leaf, new-key inserts that split leaf/internal pages, non-empty deletes, empty-leaf collapse, root-only single-child compression, adjacent leaf/internal merge when two siblings fit in one page, and adjacent leaf/internal redistribution when they do not now use copy-on-write paths from the changed leaf back to the root, retiring only replaced pages and old overflow chains after the new root is published. The explicit B+tree space policy is conservative: `page_btree_verify_space_policy` rejects adjacent siblings under the same parent when they can still be merged into one page. This proves multi-level page structure, split propagation, large-value recovery semantics, checkpoint-safe page reuse, partial incremental write behavior, and a first measurable utilization invariant without claiming final Berkeley DB-style cleaner compaction or production performance behavior.

`page_catalog.nu`, `page_checkpoint.nu`, `page_replay.nu`, `page_catalog_verify.nu`, and `page_inspect.nu` connect the v2 structures to the existing WAL. The live catalog owns named database state plus allocator/free-list counters; checkpoint publish/load entry points sit behind `page_checkpoint.nu`; reopen and durable inspection route through `page_replay.nu`; catalog ownership and space-policy checks are named in `page_catalog_verify.nu`; and operational tools share `page_inspect.nu` instead of each reinterpreting the page file and WAL. V2 uses a distinct `page-checkpoint` log record whose payload begins with `NCP2`. Version `1` is the historical snapshot-assisted payload. Version `4` flushes dirty pages first, then publishes page-file identity, the environment page allocation frontier, checkpoint-safe reusable page ids, and per-database root/next-page metadata without entry snapshots. Checkpoint publication runs catalog structural verification before opening or writing the page file, so broken roots, invalid overflow chains, duplicate reachable page ids, and free-list overlap cannot become a new recovery boundary. Recovery loads the newest valid v2 checkpoint, validates referenced page-file roots, rebuilds any transaction write sets that were still pending at that boundary, then replays later WAL records. Transactional records remain private until a commit record is seen; uncommitted and aborted write sets are discarded.

The public API facade now delegates selected-engine work to `legacy_engine.nu` and `page_engine.nu` while keeping handle ownership rules unchanged. `transaction_put` and `transaction_delete` still append WAL records and keep writes private; `transaction_commit` asks the PageV2 engine boundary to acquire affected writer gates before appending the commit record, then applies the committed write set to the selected engine. Transaction close/cleanup behavior goes through `txn_runtime.nu`, so append failure, sync ambiguity, and post-commit apply failure keep one shared lifecycle path. If a snapshot cursor holds a read slot, commit fails with `DbLockConflict` before the commit record is written, so the uncommitted write records remain invisible to recovery. If a commit record is already visible in WAL but live tree application fails, the environment is marked recovery-required so later mutating APIs fail with `DbRecoveryRequired` until the owner closes and reopens through WAL recovery. Non-cursor transaction reads are latest-visible reads with read-your-writes overlay backed by B+tree descent to the target leaf, while public cursors are the stable snapshot read surface. `cursor_open` creates a v2 snapshot cursor over the page-backed tree when the database belongs to a `PageV2` environment, and the legacy sorted-tree cursor remains the default for legacy environments.

Fault injection is disabled by default and exists only for deterministic verification. The fault vocabulary is package-owned in `src/fault.nu`, while the current implementation state lives in the always-loaded error module to stay below NURL's import-graph lexer limit. WAL append/sync, post-commit apply, checkpoint append, page write/sync, tail truncate, recovery read, and close hooks can be armed by tests to force one boundary failure and then automatically reset.

The user-facing v2 boundary is documented in `docs/production-v2.md`. That document is the source of truth for current durability modes, isolation limits, non-goals, and verification commands.

The systemic refactor target is documented in `docs/refactor-architecture-map.md`. That map is the review baseline for moving responsibilities out of `env.nu`, `page_btree.nu`, and `page_catalog.nu` without changing public APIs, on-disk formats, production-profile semantics, or release-gate claims.

Environment ownership is always guarded inside one process. `env_open` registers the configured home path before opening the log, rejects a second live handle for the same home with `DbEnvOpen`, and unregisters only after `env_close` succeeds. If log close fails, `env_close` returns the storage error while keeping the environment handle, registry entry, and production owner lock live so the owner can retry close without admitting a duplicate opener. If only the production manifest clean-marker write fails during close, the manifest remains dirty and `env_close` still succeeds; the next open treats the dirty marker as a normal recovery prompt. This prevents duplicate in-process log handles from allocating the same next LSN. Production mode adds a home-local `owner.lock` directory that rejects a second process owner; it is still single-owner exclusion, not multi-process shared access.

Log scanning accepts incomplete records only at the physical tail of the latest log file, and `log_open` truncates that tail before the next append. Complete records with invalid magic, unsupported versions, bad record types, length mismatches, or checksum mismatches fail the scan with a package error. Because cleaning can remove older log files, `log_open` resumes appends at the highest existing hex log file id rather than assuming file ids are contiguous. `LogScanResult` also carries per-record file ids, encoded record lengths, and per-file sizes so recovery and cleaner maintenance can make checkpoint-boundary decisions from the same scan that decoded the records.

Database `put`, `get`, and `delete` are currently autocommit operations. Writes append package-owned put/delete records to the log, then update the in-memory tree. Reopening an environment replays catalog and data records to rebuild visible state. The tree module is intentionally a small sorted-index slice first; replacing its internals with a real high-fanout B+tree should not change the public database or cursor API.

Transactions use deterministic no-wait record locks keyed by database id and byte key. Transactional put/delete records are written with a nonzero transaction id, remain private in the transaction write set, and become globally visible only after the commit record is appended. Abort and uncommitted records are ignored during replay. Autocommit database operations are layered over begin/write/commit.

Storage append failure during an explicit transaction is fatal to that transaction. `transaction_put` and `transaction_delete` acquire a record lock before writing the log record; if the append fails, nurl-db releases all locks held by the transaction, clears the private write set, marks the transaction inactive, and returns the original storage error. `transaction_commit` follows the same cleanup rule if appending the commit record fails: the writes are not applied to the visible tree, the transaction becomes closed, and later transactions can acquire the same record locks. If the commit record append succeeds but the following sync fails, the error is classified as `DbDurabilityAmbiguous`; the transaction is closed and applied to the visible tree because normal recovery can see the commit record, but callers did not receive a durable-success promise. If live apply fails after the commit record is visible, the error is classified as `DbRecoveryRequired`; the transaction is closed, locks are released, and the environment refuses further mutating work so recovery can replay the committed record from WAL. Any earlier uncommitted records for a transaction without a commit record remain harmless because replay ignores transactions without a commit record.

Checkpoints are durable snapshot records. A checkpoint captures the current catalog, visible tree contents, and next id counters; environment open restores the newest checkpoint snapshot first, then replays only later records. Checkpoint creation is rejected while write locks exist so no transaction can commit after the checkpoint with pre-checkpoint write records that would otherwise be skipped. Checkpoint writes force a log sync even when normal write durability is `NoSync`, because checkpoints are recovery and cleaner safety boundaries.

Cleaning is explicit and conservative. `env_clean` first writes a fresh checkpoint. Legacy cleanup then uses `cleaner_retire_before_checkpoint_lsn`, while `PageV2` routes through `page_cleaner_clean_home`: live catalog verification, latest page-checkpoint validation, recovery preflight from `pages-v2.ndp` plus remaining WAL, and only then file-granular log retirement. Files at or after the checkpoint file are retained, even if they contain some older records. Cleaner stats report WAL bytes, retained log files, checkpoint file, page-file bytes, and checkpoint-published free/retired page counts. `cleaner_file_utilization_home` reports live/obsolete bytes using that same scan-backed file boundary.

The public API is byte-first. `database_get`, `cursor_key`, and `cursor_value` return owned `Vec[u]` copies that callers must free. `database_get_str` and `transaction_get_str` return owned `String` values. Environment handles are closed with `env_close`; database, transaction, and cursor handles are freed with `database_free`, `transaction_free`, and `cursor_free`. Environment state owns the underlying catalog, trees, locks, and log, so child handles are registered against their parent environment. `env_close` returns `DbHandleOpen` while any database, transaction, or cursor handle is still live, preventing environment memory from being freed out from under child handles.

Bindings are intentionally shallow. String helpers encode NUL-terminated NURL strings as bytes and decode stored bytes back into owned strings. Integer helpers encode NURL `i` values as 8-byte big-endian buffers; this preserves cursor ordering for non-negative integers encoded by the helper, but negative ordering is not a supported guarantee yet. Raw `Vec[u]` APIs remain the source of truth.
