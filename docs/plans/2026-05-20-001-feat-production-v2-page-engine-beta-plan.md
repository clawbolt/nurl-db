---
title: feat: Add Production V2 Page Engine
type: feat
status: active
date: 2026-05-20
origin: docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md
deepened: 2026-05-20
---

# feat: Add Production V2 Page Engine

## Overview

Add an experimental v2 storage engine for `nurl-db` that moves the package from a Berkeley DB Java Edition-inspired prototype toward a production-grade, single-process embedded ordered key/value database. The current engine remains the default and continues to serve as a working baseline. The v2 engine is selected explicitly through configuration and preserves the public API semantics while replacing the sorted in-memory tree with a page-cache-backed B+tree, WAL-backed recovery, durable checkpoints, and crash-safety verification.

This plan is a Deep plan because it touches the package API, environment lifecycle, WAL semantics, page storage, B+tree structure, transaction visibility, recovery, test harnesses, documentation, and future migration path.

All paths in this plan are relative to the `nurl-db/` package root unless prefixed with `nurl-repo/` or another workspace path.

## Problem Frame

The origin document defines the next step as a production-oriented v2 engine, not Berkeley DB compatibility. `nurl-db` already models environments, named databases, byte keys, cursors, transactions, checkpoints, recovery, and conservative cleaning, but its ordered index is still an in-memory sorted slice rebuilt from the log. The next milestone should prove the core storage invariants that matter for a production embedded database: durable commits survive crash and injected I/O failure, uncommitted writes never become visible after recovery, and ordered traversal remains structurally valid. See origin: `docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md`.

Berkeley DB and Berkeley DB Java Edition are reference models for architecture and correctness pressure: environment-owned subsystems, access method boundaries, WAL-before-page-flush ordering, checkpoint/recovery safety points, transaction/lock discipline, and cleaner conservatism. They are not API, file-format, or implementation sources.

## Requirements Trace

- R1. Single-process embedded environment first; cross-process coordination and HA remain out of scope. The plan keeps the existing same-process ownership model and does not add replication or multi-process locking.
- R2. General ordered KV workload: v2 must support point lookup, insert, update, delete, ordered cursor scans, and transactional updates over byte keys and values.
- R3. Default commit is strongly durable: `Sync` remains the default, and v2 commit must force the WAL commit boundary before reporting success.
- R4. Weaker durability modes remain explicit opt-ins: keep `NoSync` and `WriteNoSync` as current names, and make docs/tests distinguish visibility from crash durability.
- R5. Phased transaction isolation: v2 starts with multiple stable readers or one writer, using environment-level read/write gating before claiming stronger serializable concurrency.
- R6. Hybrid storage design: v2 uses a page-cache-backed B+tree for ordered data and append-only WAL for recovery, not a full JE no-overwrite cleaner model.
- R7. First B+tree milestone: fixed-size pages, leaf/internal pages, splits, root split, ordered cursor traversal, dirty tracking, and flush/recovery integration.
- R8. Crash-safety is the first release gate: durable committed data recovers, uncommitted data does not appear, and ordered scans remain valid after failure.
- R9. Verification combines deterministic fault injection with randomized kill/reopen testing.
- R10. v2 is built alongside the current engine; the current engine remains usable.
- R11. v2 is reachable through the same public API semantics behind an explicit experimental selector.
- R12. Berkeley DB concepts guide terminology and correctness criteria while the implementation remains clean-room.

## Scope Boundaries

- No Berkeley DB Java Edition API compatibility.
- No Berkeley DB or JE file-format compatibility.
- No Oracle source, tests, derived implementation details, or compatibility layer.
- No HA, replication, elections, network restore, or multi-node recovery in this milestone.
- No cross-process environment locking beyond the current documented same-process guard.
- No full serializable concurrency claim.
- No MVCC snapshot engine.
- No delete merge/rebalance, page freelist, overflow pages, large-value storage, BIN-delta, or full JE-style cleaner in the first v2 milestone.
- No performance claim until the crash-safety harness exists and passes repeatably.

## Context & Research

### Relevant Code and Patterns

- `README.md`: Current package status, public API shape, explicit non-goals, handle ownership rules, default `Sync` durability.
- `docs/architecture.md`: Current environment/log/tree/transaction/checkpoint/cleaner architecture and import-root convention.
- `docs/format.md`: Current v1 `.ndb` record layout and clean-room format boundary.
- `src/config.nu`: `EnvConfig` and `DurabilityPolicy`; default policy is already `Sync`.
- `src/db.nu`: Umbrella import; new v2 modules must be reachable here when public.
- `src/env.nu`: Environment lifecycle, catalog replay, transaction operations, child-handle accounting, checkpoint and cleaner entry points.
- `src/log.nu`: Append-only `.ndb` log manager, LSN allocation, rotation, scan metadata, tail truncation, and durability policy application.
- `src/tree.nu` and `src/cursor.nu`: Existing public behavior for ordered key operations and cursor traversal; v2 should preserve semantics, not internals.
- `src/lock.nu` and `src/txn.nu`: Current no-wait record lock and private write-set patterns.
- `tests/run_tests.sh`: Package test runner creates a temporary import root because current NURL imports are compiler-cwd sensitive.
- `tests/integration_test.nu`, `tests/log_test.nu`, `tests/recovery_test.nu`, `tests/checkpoint_test.nu`, `tests/txn_test.nu`, `tests/lifecycle_test.nu`: Existing coverage to mirror for v2 and differential tests.
- `nurl-repo/stdlib/std/fs.nu`: Durable file primitives available to v2: positional read/write, truncate, sync, atomic rename, directory sync, and durable close.

### Institutional Learnings

- No `docs/solutions/` directory or critical-patterns file exists in this workspace. There are no local institutional learnings to carry forward.

### External References

- Local synthesis: `../berkeley-db-research.md` from the workspace root
- Oracle Berkeley DB architecture guide: https://docs.oracle.com/database/bdb181/html/programmer_reference/arch.html
- Oracle Berkeley DB transaction guide: https://docs.oracle.com/database/bdb181/html/programmer_reference/txn.html
- Oracle Berkeley DB two-phase locking guide: https://docs.oracle.com/database/bdb181/html/programmer_reference/lock_twopl.html
- Oracle Berkeley DB logging and recovery guide: https://docs.oracle.com/database/bdb181/html/programmer_reference/log.html
- Oracle Berkeley DB recoverability notes: https://docs.oracle.com/database/bdb181/html/programmer_reference/transapp_reclimit.html
- Oracle Berkeley DB Java Edition product overview: https://www.oracle.com/partners/campaign/index-093405.html

## Key Technical Decisions

- Use an explicit engine selector in `EnvConfig`: v2 must be opt-in. The legacy engine remains the default until v2 crash-safety verification is strong enough to revisit the default.
- Preserve public API semantics: `env_open`, `env_open_database`, `database_put/get/delete`, `cursor_*`, `transaction_*`, and bindings should behave the same from a caller perspective unless docs explicitly mark v2-only errors or limitations.
- Use v2-specific modules instead of folding page logic into the current sorted-slice modules: this keeps the current engine stable and makes v2 easier to review.
- Preserve named database boundaries explicitly: v2 should treat the environment catalog as a durable map from database ID/name to a per-database B+tree root. A checkpoint must publish a catalog/root map that is internally consistent, not just a single global tree root.
- Keep WAL as the durability authority: commit success in `Sync` means the commit boundary has been forced to stable storage. Page flushes must never outrun the WAL boundary they depend on.
- Use no-steal transaction application in the first v2 milestone: explicit transaction writes stay private until commit; only committed writes enter the page cache. This avoids first-milestone undo complexity while satisfying crash-safety requirements.
- Use conservative shadow page/root publication for v2 checkpoints: dirty committed pages are written as new page versions, synced, and only then published through checkpoint metadata. This avoids depending on in-place page overwrite safety before the project has page-level recovery or a freelist.
- Use multiple-readers-or-one-writer gating for first isolation: read handles and cursors can coexist; writes are exclusive. This gives stable reader behavior without introducing MVCC.
- Treat fault injection as test-only infrastructure: it should be configured through test-facing hooks or config fields that default to disabled and do not burden normal users.

## Open Questions

### Resolved During Planning

- Durability policy names: Keep the existing `Sync`, `WriteNoSync`, and `NoSync` names. Clarify that only `Sync` promises crash recovery for commits by default.
- Stable-read mechanism: First milestone uses environment-level read/write gating. Multiple readers may coexist; writers require exclusive access. Cursors hold a read slot until freed.
- Page identity and root tracking: Use stable page IDs with fixed-size page records. Publish per-database durable roots through v2 checkpoint metadata rather than trusting a partially updated data-file header.
- Catalog and named databases: Keep database create/open semantics compatible with the current API. V2 recovery must restore database IDs, names, next database ID, and each database's root page from the checkpoint plus post-checkpoint WAL.
- Checkpoint ordering: Flush and sync the page versions referenced by the new per-database root map before appending and syncing the checkpoint record that publishes that map.
- Fault-injection approach: Add deterministic injection points at the WAL, page-file, checkpoint, and recovery boundaries, then add randomized kill/reopen as a separate long-run confidence harness.
- Experimental selection surface: Add an explicit v2 engine selector to `EnvConfig` while keeping the legacy engine as default.

### Deferred to Implementation

- Exact helper names and struct layouts inside each new module: these depend on NURL ergonomics during implementation.
- Final page header field ordering and checksum algorithm: the plan requires versioning, page IDs, type, LSN, and checksum, but implementation can choose the most maintainable encoding.
- Default fixed page size: choose a practical initial size during implementation, then document it as experimental.
- Maximum key/value size for the first page format: first milestone returns a package error for entries that do not fit a page.
- Whether v2 checkpoint metadata reuses the current checkpoint record kind with versioned payloads or adds a new record kind: decide while updating `src/format.nu` and `docs/format.md`.
- Whether v2 test-only fault hooks live entirely in `src/fault.nu` or are threaded through small per-layer callback structs.

## High-Level Technical Design

> *This illustrates the intended approach and is directional guidance for review, not implementation specification. The implementing agent should treat it as context, not code to reproduce.*

```mermaid
flowchart TD
    API["Public nurl-db API"] --> Env["env.nu environment facade"]
    Env --> Selector["EnvConfig engine selector"]
    Selector --> Legacy["Current legacy engine"]
    Selector --> V2["Experimental v2 page engine"]

    V2 --> Catalog["V2 catalog and root map"]
    V2 --> Gate["Read/write gate"]
    V2 --> Wal["Existing WAL/log manager"]
    V2 --> Cache["V2 page cache"]
    Cache --> Btree["V2 B+tree pages"]
    Cache --> PageFile["V2 page file"]
    V2 --> Recovery["V2 recovery/checkpoint"]
    V2 --> Fault["Test-only fault injection"]

    Catalog --> Recovery
    Wal --> Recovery
    PageFile --> Recovery
    Fault -. tests only .-> Wal
    Fault -. tests only .-> PageFile
    Fault -. tests only .-> Recovery
```

```mermaid
sequenceDiagram
    participant User
    participant Env as V2 Environment
    participant WAL
    participant Cache as Page Cache
    participant PageFile

    User->>Env: transaction_commit
    Env->>WAL: append commit boundary
    WAL-->>Env: forced when Sync
    Env->>Cache: apply private writes as dirty committed pages
    Env-->>User: commit success

    User->>Env: checkpoint
    Env->>Cache: materialize new per-database roots and dirty page versions
    Cache->>PageFile: write page versions
    PageFile-->>Cache: sync complete
    Env->>WAL: append checkpoint metadata with catalog/root map
    WAL-->>Env: sync complete
```

## Implementation Units

- [ ] **Unit 1: Engine Selection and Legacy Preservation**

**Goal:** Add an explicit v2 engine selection surface without changing the default behavior or destabilizing the current engine.

**Requirements:** R1, R10, R11, R12

**Dependencies:** None

**Files:**
- Modify: `src/config.nu`
- Modify: `src/db.nu`
- Modify: `src/env.nu`
- Create: `src/engine.nu`
- Create: `src/page_engine.nu`
- Test: `tests/engine_selection_test.nu`
- Test: `tests/legacy_engine_regression_test.nu`
- Modify: `README.md`
- Modify: `docs/architecture.md`

**Approach:**
- Add a package-owned engine kind to `EnvConfig`, defaulting to the current engine.
- Introduce a small internal engine boundary that lets `env.nu` dispatch to either the current engine or the v2 engine while preserving public handle types and caller-facing semantics.
- Keep legacy behavior as the reference path for existing tests.
- Make the v2 selector explicit and experimental in docs. Early v2 entry points may be skeletal until later units supply full behavior, but they must fail clearly rather than silently falling back.

**Execution note:** Characterization-first. Preserve current behavior before moving API dispatch logic.

**Patterns to follow:**
- `src/config.nu` for simple enum/config naming.
- `src/env.nu` child-handle accounting and same-process environment guard.
- `tests/lifecycle_test.nu` for handle lifecycle assertions.

**Test scenarios:**
- Default `env_config_default` opens the legacy engine and existing database operations behave as before.
- Setting the experimental v2 engine selector opens the v2 path and reports an explicit unsupported/incomplete error until the relevant unit lands.
- Legacy tests continue to exercise the current engine without requiring v2 setup.

**Verification:**
- The current engine remains the default and observable public behavior does not regress.
- A caller can opt into v2 explicitly without new public API families such as `page_env_open`.

- [ ] **Unit 2: V2 Page Format and Page File Primitives**

**Goal:** Define the fixed-page storage contract and durable page-file primitives used by the v2 B+tree.

**Requirements:** R6, R7, R8, R12

**Dependencies:** Unit 1

**Files:**
- Create: `src/page_format.nu`
- Create: `src/page_file.nu`
- Modify: `src/errors.nu`
- Create: `docs/page-format.md`
- Test: `tests/page_format_test.nu`
- Test: `tests/page_file_test.nu`

**Approach:**
- Define a clean-room v2 page format with magic, version, page ID, page type, page LSN, payload length or slot metadata, and checksum.
- Support leaf and internal pages first. Add metadata/checkpoint helper pages only when the checkpoint design requires them; do not add overflow pages in this milestone.
- Use fixed-size pages and reject entries that cannot fit the first-page format.
- Build page-file helpers on `durable_file_read_at`, `durable_file_write_at`, `durable_file_sync`, `durable_file_truncate`, and `dir_sync` from `nurl-repo/stdlib/std/fs.nu`.
- Treat page checksums as corruption detection. Recovery should never silently load a page with invalid magic, unsupported version, mismatched ID, length mismatch, or bad checksum.

**Patterns to follow:**
- `src/format.nu` for explicit magic/version gates and encode/decode tests.
- `src/log.nu` for file path construction and package-owned error mapping.
- `docs/format.md` for clearly documented experimental file format boundaries.

**Test scenarios:**
- Encode/decode round-trips for leaf and internal pages.
- Bad magic, unsupported version, page ID mismatch, truncated page, and checksum mismatch fail deterministically.
- Positional page writes and reads preserve page boundaries.
- Page sync and close errors propagate as `NurlDbErr` variants rather than being swallowed.

**Verification:**
- v2 has a documented page format independent from the `.ndb` WAL format.
- Page-file helpers can read, write, sync, and validate fixed-size pages without involving B+tree logic.

- [ ] **Unit 3: Page Cache, Dirty Tracking, and Read/Write Gate**

**Goal:** Add the in-process page cache lifecycle that v2 uses for stable reads, exclusive writes, dirty page tracking, and safe flush boundaries.

**Requirements:** R1, R5, R6, R7, R8

**Dependencies:** Unit 2

**Files:**
- Create: `src/page_cache.nu`
- Modify: `src/page_engine.nu`
- Modify: `src/errors.nu`
- Test: `tests/page_cache_test.nu`
- Test: `tests/page_read_write_gate_test.nu`

**Approach:**
- Cache decoded pages by page ID and track page state: clean, dirty committed, pinned/read-active, and flushing.
- Implement the first isolation gate as multiple readers or one writer. Cursor/read handles hold a read slot; write transactions require the write slot.
- Keep uncommitted transaction writes out of the page cache. The page cache only receives committed write batches after the WAL commit boundary succeeds.
- Flush dirty committed pages in a deterministic order and return failures without publishing new checkpoint metadata.
- Use conservative shadow page/root publication for the first milestone: dirty pages become new durable page versions, and old page versions remain valid until a future cleanup feature.

**Technical design:** Directional state model, not implementation specification.

```mermaid
stateDiagram-v2
    [*] --> Clean
    Clean --> Pinned: reader or cursor opens
    Pinned --> Clean: reader or cursor closes
    Clean --> DirtyCommitted: committed write batch applied
    DirtyCommitted --> Flushing: checkpoint or flush starts
    Flushing --> Clean: page write and sync succeed
    Flushing --> DirtyCommitted: write, sync, or fault fails
```

**Patterns to follow:**
- `src/env.nu` child-handle counters for lifecycle ownership.
- `src/lock.nu` for deterministic no-wait conflict behavior.
- `tests/lifecycle_test.nu` for close-with-live-handle behavior.

**Test scenarios:**
- Multiple readers can coexist.
- A writer receives a deterministic conflict error while readers are active.
- A reader or cursor remains stable while it holds its read slot.
- Dirty pages are not marked clean if a write, sync, or injected failure occurs.
- Page cache frees owned pages without leaking borrowed buffers.

**Verification:**
- v2 has a clear state lifecycle for page ownership, pins, dirty pages, and flush failure.
- The first isolation model is documented and test-covered without claiming MVCC or full serializable behavior.

- [ ] **Unit 4: Minimal V2 B+tree Pages and Ordered Cursor**

**Goal:** Implement the first real page-backed ordered index: leaf pages, internal pages, page splits, root split, lookup, put, delete marker behavior, and ordered traversal.

**Requirements:** R2, R6, R7, R8

**Dependencies:** Unit 3

**Files:**
- Create: `src/page_btree.nu`
- Create: `src/page_cursor.nu`
- Modify: `src/page_engine.nu`
- Test: `tests/page_btree_test.nu`
- Test: `tests/page_cursor_test.nu`
- Test: `tests/page_btree_split_test.nu`

**Approach:**
- Implement lexicographic byte-key ordering consistent with `src/tree.nu`.
- Support fixed-size leaf and internal pages with key/value entries in leaves and routing keys in internal pages.
- Maintain a separate root per named database; database ID remains part of the higher-level routing/catalog state rather than being folded into key comparison.
- Implement insert/update and split propagation, including root split.
- Implement delete as tombstone removal or leaf-local compaction only. Do not implement merge/rebalance or page reuse in this milestone.
- Implement cursor traversal over leaf order. Cursor stability comes from the read slot held through the cursor lifecycle.
- Surface "entry too large for page" as a package error rather than adding overflow pages early.

**Execution note:** Test-first for ordering, split boundaries, and cursor traversal. These are the easiest places to introduce subtle corruption.

**Patterns to follow:**
- `src/tree.nu` for lexicographic byte comparison and owned key/value copy behavior.
- `src/cursor.nu` for caller-facing cursor movement semantics.
- `tests/tree_test.nu` and `tests/cursor_test.nu` for expected order and seek behavior.

**Test scenarios:**
- Empty tree lookup and cursor operations behave like the current engine.
- Insert/update/delete preserve sorted order.
- Leaf split preserves all keys and values.
- Root split creates a valid internal root and all keys remain findable.
- Two named databases can contain identical byte keys without cross-contamination.
- `cursor_first`, `cursor_next`, `cursor_prev`, `cursor_seek`, `cursor_key`, and `cursor_value` match legacy behavior.
- Deleting keys from leaves does not corrupt subsequent scans, even without merge/rebalance.

**Verification:**
- The v2 B+tree can operate entirely through page IDs and page-cache access, not through the legacy sorted in-memory tree.
- Differential tests can compare v2 ordered behavior with the current engine for supported key/value sizes.

- [ ] **Unit 5: V2 WAL, Checkpoint, and Recovery Integration**

**Goal:** Connect v2 page state to the existing WAL and add recovery rules that satisfy crash-safety before v2 becomes useful through the public API.

**Requirements:** R3, R4, R6, R8, R9, R12

**Dependencies:** Units 2, 3, and 4

**Files:**
- Modify: `src/format.nu`
- Modify: `src/log.nu`
- Modify: `src/recovery.nu`
- Create: `src/page_catalog.nu`
- Create: `src/page_recovery.nu`
- Modify: `src/page_engine.nu`
- Modify: `docs/format.md`
- Modify: `docs/page-format.md`
- Test: `tests/page_checkpoint_test.nu`
- Test: `tests/page_recovery_test.nu`
- Test: `tests/page_wal_ordering_test.nu`

**Approach:**
- Reuse the existing WAL manager for LSN allocation, log rotation, checksum validation, partial-tail handling, and durability policy application.
- Add v2 checkpoint metadata that records the durable catalog/root map, page-file allocation boundary, next ID counters, and checkpoint LSN.
- Replay database create records and data records into the correct per-database B+tree. Recovery must never apply a record to a database root that was not present in the recovered catalog.
- Maintain first-milestone no-steal semantics: transactional put/delete records can exist before commit, but only committed write sets are applied to pages.
- In `Sync`, force the WAL commit boundary before applying committed writes to the page cache and before reporting commit success.
- Checkpoint ordering must be: flush/sync all page versions referenced by the new per-database root map, then append/sync checkpoint metadata that publishes that map.
- Recovery must load the newest valid v2 checkpoint, then replay committed WAL records after the checkpoint LSN. Incomplete transactions and aborted transactions must not appear.
- Bad complete WAL records remain fatal; incomplete records are acceptable only at the physical tail according to existing log behavior.

**Patterns to follow:**
- `src/log.nu` for scan metadata and partial tail behavior.
- `src/env.nu` `__catalog_replay` for checkpoint-first then replay-after-checkpoint shape.
- `tests/recovery_test.nu`, `tests/checkpoint_test.nu`, and `tests/log_test.nu` for recovery and corruption expectations.

**Test scenarios:**
- Durable committed transaction recovers after close/reopen and simulated crash reopen.
- Transaction with put/delete records but no commit does not recover.
- Commit record with `Sync` durability recovers even if dirty pages were not flushed before crash.
- Checkpoint reduces replay start and still preserves all durable committed data.
- Crash after page flush but before checkpoint publication recovers from the previous root plus WAL.
- Crash after checkpoint publication recovers from the new root without replaying older log history.
- Recovery restores multiple named databases, their IDs, and their separate roots without mixing keys across databases.
- Corrupt complete WAL record fails recovery; partial latest tail is truncated and ignored.

**Verification:**
- v2 recovery can rebuild a valid B+tree from checkpoint plus WAL replay.
- Checkpoint and WAL ordering are documented clearly enough for future cleaner/freelist work.

- [ ] **Unit 6: Public API Parity, Transactions, and Differential Tests**

**Goal:** Make v2 usable through the existing public API semantics behind the explicit engine selector and prove parity for the supported ordered-KV workload.

**Requirements:** R2, R3, R4, R5, R10, R11

**Dependencies:** Unit 5

**Files:**
- Modify: `src/env.nu`
- Modify: `src/txn.nu`
- Modify: `src/cursor.nu`
- Modify: `src/bind.nu`
- Modify: `src/db.nu`
- Modify: `src/page_engine.nu`
- Test: `tests/page_engine_api_test.nu`
- Test: `tests/page_txn_test.nu`
- Test: `tests/page_lifecycle_test.nu`
- Test: `tests/engine_differential_test.nu`

**Approach:**
- Route `env_open`, `env_open_database`, `database_put/get/delete`, `cursor_*`, `transaction_*`, and binding helpers through the selected engine while keeping caller-facing APIs stable.
- Preserve current handle ownership rules: database, transaction, and cursor handles must be freed before `env_close`; `env_close` returns `DbHandleOpen` while children are live.
- Preserve explicit transaction semantics: write operations remain private until commit; abort clears private writes; storage append failure closes the transaction safely.
- For v2, use the read/write gate to reject conflicting operations deterministically in the first milestone.
- Add differential tests that run the same logical operation sequences against legacy and v2 for supported entry sizes and compare visible data and cursor order.

**Execution note:** Characterization-first for API parity. Differential tests should describe behavior before internal implementation details become complex.

**Patterns to follow:**
- `src/bind.nu` for thin helper wrappers over raw byte APIs.
- `tests/integration_test.nu` for end-to-end create/open/put/commit/reopen/scan/clean shape.
- `tests/txn_append_failure_test.nu` for storage failure transaction shutdown expectations.

**Test scenarios:**
- Autocommit put/get/delete through v2 matches legacy behavior.
- Explicit transaction commit, abort, delete, and read-your-writes behavior matches legacy behavior where v2 supports it.
- V2 rejects unsupported large entries clearly.
- V2 cursor traversal matches legacy order.
- Two named databases with overlapping keys retain independent values across close/reopen.
- Live database, transaction, and cursor handles prevent `env_close`.
- A writer conflicts deterministically with active readers/cursors according to the first isolation model.

**Verification:**
- A package user can select v2 through configuration and keep using the same public API.
- Supported operation sequences produce matching visible state between legacy and v2.

- [ ] **Unit 7: Deterministic Fault Injection and Crash-Safety Harness**

**Goal:** Add the verification infrastructure that makes crash-safety the first v2 release gate.

**Requirements:** R8, R9

**Dependencies:** Units 5 and 6

**Files:**
- Create: `src/fault.nu`
- Modify: `src/log.nu`
- Modify: `src/page_file.nu`
- Modify: `src/page_cache.nu`
- Modify: `src/page_recovery.nu`
- Test: `tests/fault_injection_test.nu`
- Test: `tests/page_crash_matrix_test.nu`
- Create: `tests/crash_worker.nu`
- Create: `tests/run_crash_safety.sh`
- Modify: `tests/run_tests.sh`

**Approach:**
- Introduce test-only fault points at WAL append, WAL sync, page write, page sync, checkpoint metadata append/sync, recovery read, tail truncation, and close.
- Fault points should support fail-before, fail-after, short-write/partial-write where the underlying primitive can model it, and corruption injection for checksum validation.
- Add deterministic matrix tests that run one fault point at a time, reopen the environment, and assert the expected state: durable commits present, uncommitted writes absent, ordered scan valid, or explicit corruption error when recovery must refuse unsafe data.
- Add a randomized kill/reopen worker and driver after deterministic coverage exists. The random harness should be a confidence layer, not the only proof.
- Keep fault infrastructure disabled by default and avoid exposing it as normal production API.

**Technical design:** Directional fault matrix, not an exhaustive implementation specification.

| Fault boundary | Expected recovery outcome |
|---|---|
| Before WAL commit append | Transaction is not durable and must not appear |
| After WAL commit sync, before page flush | Transaction recovers through WAL replay |
| During page write or page sync | New checkpoint is not published; previous checkpoint plus WAL remains authoritative |
| After page sync, before checkpoint sync | Recovery uses previous checkpoint plus WAL |
| After checkpoint sync | Recovery uses the new checkpoint catalog/root map when validation succeeds |
| Corrupt complete WAL or page | Recovery returns a corruption error rather than silently accepting bad state |

**Execution note:** Test-first. Each fault point should start with a precise expected recovery outcome before broad randomized tests are added.

**Patterns to follow:**
- `tests/log_test.nu` for partial-tail and corruption scenarios.
- `tests/recovery_test.nu` for reopen validation.
- `tests/run_tests.sh` for NURL compile/run conventions.

**Test scenarios:**
- Crash or failure before commit sync does not recover that transaction as durable.
- Failure after commit sync but before page flush recovers through WAL replay.
- Failure during page flush does not publish a checkpoint that depends on the failed pages.
- Failure after page sync but before checkpoint sync recovers from the previous checkpoint plus WAL.
- Corrupt checkpoint metadata is skipped or rejected according to the documented recovery rule; it must not silently publish a bad root.
- Random kill/reopen workload preserves durable commits and scan order over repeated runs.

**Verification:**
- Crash-safety claims are backed by deterministic failure tests, not only happy-path reopen tests.
- The random crash harness can run independently from the ordinary fast test suite when desired.

- [ ] **Unit 8: Documentation, Examples, and Production Boundary Notes**

**Goal:** Document v2 guarantees honestly, add examples for experimental selection, and make the first production boundary clear to users and future implementers.

**Requirements:** R1, R3, R4, R8, R10, R11, R12

**Dependencies:** Units 1 through 7

**Files:**
- Modify: `README.md`
- Modify: `docs/architecture.md`
- Modify: `docs/format.md`
- Modify: `docs/page-format.md`
- Create: `docs/production-v2.md`
- Create: `examples/page_v2_basic.nu`
- Create: `examples/page_v2_recovery.nu`
- Test: `tests/page_v2_examples_test.nu`

**Approach:**
- Add a v2 status section that clearly distinguishes legacy default behavior from experimental v2 behavior.
- Document the exact durability promises for `Sync`, `WriteNoSync`, and `NoSync`.
- Document the first isolation model: multiple readers or one writer, no MVCC, no full serializable claim.
- Document page-format experimental status and non-compatibility with Berkeley DB/JE.
- Document crash-safety verification expectations and which tests/harnesses support those claims.
- Add examples that select v2 explicitly and exercise put/get/reopen and recovery-focused scenarios.

**Patterns to follow:**
- Existing `README.md` status and limitations sections.
- Existing examples under `examples/basic.nu`, `examples/recovery.nu`, and `examples/transaction.nu`.

**Test scenarios:**
- V2 examples compile and run under the package import-root convention.
- Docs state that v2 is experimental and not the default.
- Docs do not imply Berkeley DB compatibility, HA support, MVCC, page reuse, or production performance claims.

**Verification:**
- A new reader can understand what v2 guarantees, how to enable it, what remains unsupported, and why the first milestone is crash-safety-first.

## System-Wide Impact

- **Interaction graph:** `EnvConfig` becomes the public switch for selecting storage behavior. `env.nu` must route environment, database, cursor, transaction, checkpoint, and close/free operations through the selected engine while preserving public handle semantics. V2 also introduces a catalog/root-map layer between named databases and page-backed B+tree roots.
- **Error propagation:** Page, cache, WAL, recovery, and fault failures must return package-owned `NurlDbErr` variants. V2-specific limitations should be explicit and documented rather than surfaced as generic `DbBadFormat`.
- **State lifecycle risks:** The highest-risk states are dirty page flush, checkpoint publication, live cursor/read pins, transaction commit after WAL sync, and environment close with live child handles. These need direct tests.
- **Catalog/root consistency:** Named database metadata and B+tree roots must advance atomically at checkpoint publication time. Recovery must reject or ignore states where a checkpoint publishes roots that do not match its catalog.
- **API surface parity:** Raw byte APIs, string/int bindings, cursor APIs, explicit transaction APIs, and autocommit helpers all need v2 behavior or documented v2 exclusions.
- **Integration coverage:** Unit tests alone will not prove crash safety. The plan requires differential tests, deterministic fault injection, checkpoint/recovery tests, and a random kill/reopen harness.

## Risks & Dependencies

- **Torn or partial page writes:** In-place page overwrite can corrupt the only valid root. Mitigation: first v2 milestone uses shadow page/root publication and does not publish checkpoint metadata until referenced pages are synced.
- **WAL/page ordering mistakes:** A dirty page flush before its WAL boundary is durable can make recovery lie. Mitigation: centralize commit and checkpoint ordering in v2 recovery/page engine code and test forced failures around each boundary.
- **Catalog/root mismatch:** Publishing a root map without the matching database catalog can make one database's data appear in another or make a committed database unreachable. Mitigation: v2 checkpoint metadata carries the catalog/root map together and recovery validates the relationship before accepting it.
- **Legacy/v2 drift:** Two engines can diverge in public behavior. Mitigation: differential tests over shared logical scenarios.
- **NURL import cwd sensitivity:** New tests and examples must continue to use the package import-root convention in `tests/run_tests.sh`.
- **Scope creep toward full JE:** Page reuse, cleaner rewrite, BIN-delta, overflow pages, HA, and MVCC are tempting but out of scope until crash-safety is proven.
- **Fault harness complexity:** Fault injection can leak into normal API design. Mitigation: keep it disabled by default and documented as test-only.
- **Durability primitive limits:** `durable_file_sync` and `dir_sync` are the current foundation. If their platform behavior is weaker than expected, v2 must document the limitation and avoid overstating guarantees.

## Alternative Approaches Considered

- **Replace the legacy engine in place:** Rejected because the current engine is useful as a working baseline and differential oracle.
- **Build a separate v2 public API:** Rejected because it would make migration harder and reduce confidence that v2 preserves package semantics.
- **Jump directly to Berkeley DB JE-style no-overwrite storage and cleaner:** Rejected for the first production milestone because cleaner metadata and live-record migration would obscure the core crash-safety work.
- **Classic in-place page B+tree plus WAL:** Deferred because in-place page overwrite raises torn-page recovery risks before the project has page-level undo/redo images or double-write protection.
- **MVCC snapshot isolation first:** Rejected for this milestone because stable reads can be achieved with simpler read/write gating while preserving room for stronger isolation later.

## Success Metrics

- The legacy engine remains the default and its existing test coverage remains meaningful.
- V2 can be selected explicitly through `EnvConfig` and used through the same public API semantics for supported operations.
- V2 passes ordered-KV differential tests against the legacy engine for supported key/value sizes.
- V2 recovery preserves durable commits and rejects or ignores unsafe incomplete state according to documented rules.
- Deterministic fault tests cover WAL append/sync, page write/sync, checkpoint publication, corrupt records, partial tails, and recovery reopen.
- Random kill/reopen testing can run repeated transactional workloads without losing durable commits, exposing uncommitted writes, or corrupting scan order.

## Phased Delivery

### Phase 1: Safe Parallel Skeleton

- Unit 1 establishes explicit selection and keeps legacy default behavior intact.
- Units 2 and 3 establish page format, page file, page cache, dirty lifecycle, and read/write gate.

### Phase 2: Real Ordered Storage

- Unit 4 builds the minimal page-backed B+tree and cursor behavior.
- Unit 5 connects v2 pages to WAL, checkpoint, and recovery.

### Phase 3: Public Parity and Safety Proof

- Unit 6 routes public APIs through v2 and adds differential tests.
- Unit 7 adds deterministic and randomized crash-safety validation.

### Phase 4: User-Facing Boundary

- Unit 8 documents how to use v2, what it guarantees, and what remains intentionally unsupported.

## Documentation / Operational Notes

- Keep v2 labeled experimental until the crash-safety harness is in place.
- Document that v2 is single-process only and not Berkeley DB/JE compatible.
- Document durability policies in terms of crash-recovery promises, not just file-operation names.
- Document the first isolation model plainly: multiple readers or one writer; no MVCC; no full serializable claim.
- Keep page format and WAL format versioned. Early v2 data files may not be forward-compatible.
- Random crash testing should be opt-in or separated from the fast test runner because it may be slow and timing-sensitive.

## Sources & References

- **Origin document:** [docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md](../brainstorms/2026-05-20-production-v2-page-engine-requirements.md)
- **Local Berkeley DB research:** [../berkeley-db-research.md](../../../berkeley-db-research.md)
- **Current architecture:** [docs/architecture.md](../architecture.md)
- **Current format:** [docs/format.md](../format.md)
- **Current public README:** [README.md](../../README.md)
- **Current environment implementation:** [src/env.nu](../../src/env.nu)
- **Current log manager:** [src/log.nu](../../src/log.nu)
- **Current sorted index:** [src/tree.nu](../../src/tree.nu)
- **NURL durable file primitives:** [nurl-repo/stdlib/std/fs.nu](../../../nurl-repo/stdlib/std/fs.nu)
- **Oracle Berkeley DB architecture guide:** https://docs.oracle.com/database/bdb181/html/programmer_reference/arch.html
- **Oracle Berkeley DB transaction guide:** https://docs.oracle.com/database/bdb181/html/programmer_reference/txn.html
- **Oracle Berkeley DB two-phase locking guide:** https://docs.oracle.com/database/bdb181/html/programmer_reference/lock_twopl.html
- **Oracle Berkeley DB logging guide:** https://docs.oracle.com/database/bdb181/html/programmer_reference/log.html
- **Oracle Berkeley DB recoverability notes:** https://docs.oracle.com/database/bdb181/html/programmer_reference/transapp_reclimit.html
- **Oracle Berkeley DB Java Edition product overview:** https://www.oracle.com/partners/campaign/index-093405.html
