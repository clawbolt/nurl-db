---
title: feat: Make PageV2 Production Ready
type: feat
status: active
date: 2026-05-20
origin: docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md
deepened: 2026-05-20
---

# feat: Make PageV2 Production Ready

## Overview

Move `nurl-db` from an experimental `PageV2` crash-safety alpha to a staged production-ready embedded ordered key/value database. The current `PageV2` work proves the initial shape: same public API, opt-in page engine, WAL-backed recovery, page checkpoints, deterministic fault injection, and a crash-safety harness. This plan defines the next hardening track needed before real user data should depend on it.

The target is not full Berkeley DB or Berkeley DB Java Edition compatibility. The target is a package-owned, clean-room, single-owner embedded database that can honestly support limited production use first, then broaden toward default production use after durability, recovery, operational, and performance gates are met.

All paths are relative to the `nurl-db/` package root unless explicitly prefixed with `nurl-repo/` or the workspace root.

## Problem Frame

The origin requirements set the first production direction: single-process embedded ownership, general ordered KV workload, strong durable commit by default, phased isolation, a hybrid page-cache-backed B+tree plus WAL, crash safety as the first release gate, deterministic fault injection plus randomized kill/reopen testing, and a clean-room boundary inspired by Berkeley DB concepts. See origin: `docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md`.

That milestone has now landed as an experimental opt-in engine. However, the current docs still say `PageV2` is experimental and not production safe. The largest remaining gaps are not API shape; they are production trust: cross-process exclusion for a single-owner environment, durable format/version policy, page-file-root recovery without checkpoint snapshots as the authority, complete B+tree structure and space management, stronger isolation semantics, operational tools, long-run verification, and a release gate that prevents accidental overclaiming.

## Requirements Trace

- R1. Preserve the single-owner embedded model, but enforce it strongly enough for production: same-process duplicate opens remain rejected, and a process-external environment lock prevents accidental concurrent opens from another process.
- R2. Keep the primary workload as general ordered KV: point lookups, inserts, updates, deletes, ordered cursor scans, and transactional updates over byte keys and values.
- R3. Keep `Sync` as the production default. A default successful commit must mean the WAL commit boundary reached the configured durable storage primitive.
- R4. Keep `WriteNoSync` and `NoSync` explicit opt-ins with narrowed crash promises and no production-readiness claim.
- R5. Strengthen the phased isolation model from "no reader/writer overlap" to a documented single-writer/multi-reader contract with stable cursor/read behavior and a path to stricter serializable behavior later.
- R6. Convert `PageV2` from a snapshot-assisted page alpha into a real page-file-backed B+tree engine whose durable roots and page versions can be recovered from checkpoint metadata and page files.
- R7. Complete the B+tree minimum needed for production: multi-level internal pages, split propagation, deletion safety, page allocation, free-page reuse, overflow/large-value handling, and structural verification.
- R8. Make crash safety a release gate, not just a test category: deterministic fault injection, corrupt-tail handling, randomized kill/reopen, and model-based logical verification must all pass repeatably.
- R9. Add operational primitives expected from an embedded production DB: verify, backup/restore, salvage/read-only inspection, metrics/stats, configuration validation, and compatibility documentation.
- R10. Maintain legacy engine usability and differential testing until `PageV2` earns a documented default-switch decision.
- R11. Preserve clean-room boundaries: Berkeley DB/JE concepts guide architecture and verification pressure only; APIs, tests, and formats remain package-owned.

## Scope Boundaries

- No Berkeley DB or JE API compatibility.
- No Berkeley DB or JE file-format compatibility.
- No Oracle source, tests, or derived implementation details.
- No HA, replication, elections, network restore, or multi-node recovery.
- No multi-process shared access model. A lock file may reject another process, but concurrent multi-process reads/writes are out of scope.
- No MVCC engine in this production-readiness track. If the single-writer/multi-reader gate cannot provide stable reads, return to planning before widening the concurrency model.
- No promise to make `WriteNoSync` or `NoSync` production-durable.
- No default-engine switch until the release gates in this plan pass and docs are updated to remove experimental language for the supported profile only.

## Context & Research

### Relevant Code and Patterns

- `README.md`: Current package status, public API, explicit "not a production database" warning, `PageV2` opt-in example, and current omitted production features.
- `docs/production-v2.md`: Current source of truth for `PageV2` guarantees, durability modes, isolation limits, non-goals, and verification.
- `docs/page-format.md`: Experimental fixed-page format, v2 root-map checkpoint payloads, and current page layout limits.
- `docs/architecture.md`: Existing environment ownership, WAL scan/truncate behavior, checkpoint/cleaner safety notes, import-root convention, and `PageV2` module map.
- `src/config.nu`: `EnvConfig`, `DurabilityPolicy`, and `StorageEngine` selection surface.
- `src/env.nu`: Public API dispatch, environment lifecycle, child-handle accounting, transaction lifecycle, checkpoint and cleaner entry points.
- `src/log.nu`: `.ndb` append-only WAL, LSN allocation, log scanning, tail truncation, sync behavior, and per-file scan metadata.
- `src/page_format.nu`, `src/page_file.nu`, `src/page_cache.nu`: Page encoding, durable page I/O, dirty tracking, and current multiple-readers-or-one-writer gate.
- `src/page_alloc.nu`, `src/page_btree.nu`, `src/page_cursor.nu`: Current page allocator primitive, recursive multi-level page-backed ordered index, overflow chains, structural verifier, snapshot cursor, copy-on-write point updates, no-split inserts, split propagation, non-empty deletes, empty-leaf collapse, root-only compression, conservative leaf/internal sibling merge/redistribution, and no-mergeable-sibling space policy verification.
- `src/page_catalog.nu`, `src/page_recovery.nu`: Current v2 catalog/checkpoint payload and checkpoint-aware WAL replay.
- `src/fault.nu`, `src/errors.nu`: Current fault-injection vocabulary and global fault state.
- `tests/page_*`, `tests/fault_injection_test.nu`, `tests/page_crash_matrix_test.nu`, `tests/run_crash_safety.sh`: Existing deterministic and crash-safety coverage to extend.
- `nurl-repo/stdlib/std/fs.nu`: Durable file primitives currently available; production environment locking may require an additional exclusive-create or advisory-lock primitive in `nurl-repo/stdlib/runtime.c` and `nurl-repo/stdlib/std/fs.nu`.

### Institutional Learnings

- No `docs/solutions/` directory or `docs/solutions/patterns/critical-patterns.md` file exists in this repository. There are no local institutional learnings to carry forward.

### External References

- Workspace synthesis: `../berkeley-db-research.md`
- Oracle Berkeley DB architecture guide: https://docs.oracle.com/database/bdb181/html/programmer_reference/arch.html
- Oracle Berkeley DB logging subsystem: https://docs.oracle.com/database/bdb181/html/programmer_reference/log.html
- Oracle Berkeley DB transaction subsystem: https://docs.oracle.com/database/bdb181/html/programmer_reference/txn.html
- Oracle Berkeley DB two-phase locking: https://docs.oracle.com/database/bdb181/html/programmer_reference/lock_twopl.html
- Oracle Berkeley DB recoverability notes: https://docs.oracle.com/database/bdb181/html/programmer_reference/transapp_reclimit.html
- SQLite Backup API: https://www.sqlite.org/backup.html
- SQLite integrity checks: https://www.sqlite.org/pragma.html#pragma_integrity_check
- SQLite corruption causes and durability pitfalls: https://www.sqlite.org/howtocorrupt.html
- SQLite testing discipline: https://www.sqlite.org/testing.html

## Key Technical Decisions

- Production is staged, not binary. The first target is "limited production candidate" for single-owner embedded use with `PageV2`, `Sync`, supported key/value sizes, and documented operational procedures. Only later should `PageV2` become the default engine.
- Add a cross-process exclusion lock even though multi-process shared access remains out of scope. Production single-owner means "only one process may own the environment," not "we hope only one process opens it."
- Make page files authoritative. Checkpoint metadata should publish durable per-database roots and allocation state; recovery should load and verify page files plus WAL rather than treating checkpoint snapshot entries as the permanent source of truth.
- Keep WAL-before-page-flush ordering as a hard invariant. Any page made reachable by checkpoint metadata must depend only on WAL records that were forced before or with that recovery boundary.
- Separate recoverable tails from hard corruption. A torn or incomplete physical tail may be truncated only when no complete later record depends on it; checksum, page identity, or checkpoint/root-map mismatches inside the durable prefix must become explicit corruption/verify/salvage outcomes.
- Treat manifest, page-file identity, and checkpoint root maps as one compatibility surface. Production recovery must reject mixed files from different environments before replay, because successful replay against the wrong page file is worse than a loud open failure.
- Use model/differential tests as the correctness oracle. The legacy engine and a simple in-test ordered map should both help validate `PageV2` logical behavior while the internal page layout evolves.
- Treat verification, backup, salvage, metrics, and compatibility as feature-bearing production work, not documentation afterthoughts.
- Make production release gates executable. A change cannot claim production readiness because code "looks right"; it must pass deterministic fault, randomized crash, verification, backup/restore, and soak criteria.
- Promote in two steps. First allow a documented opt-in limited-production profile; only after additional soak, compatibility, benchmark, and review gates should a separate change make `PageV2` the default engine.

## Open Questions

### Resolved During Planning

- Should this update the existing completed v2 plan or create a new plan? Create a new plan. The completed `docs/plans/2026-05-20-001-feat-production-v2-page-engine-beta-plan.md` remains historical record; this plan is the next production-readiness stage.
- Should production readiness include multi-process shared access? No. The supported production profile remains single-owner embedded, but an external lock must reject accidental concurrent process ownership.
- Should weak durability modes be production supported? Only as explicit opt-ins with reduced promises. The production-ready profile uses `Sync`.
- Should `PageV2` become default immediately after this work starts? No. Keep legacy default until production gates pass and a separate default-switch decision is documented.

### Deferred to Implementation

- Exact lock primitive: determine whether NURL runtime should expose exclusive file create, advisory file locks, or a portable lock-directory protocol after inspecting platform support.
- Exact page format version bump: decide during page layout work whether to introduce page format v2 or extend v1 with a compatible flag field.
- Exact overflow threshold: choose after measuring header/slot overhead and B+tree fanout.
- Exact benchmark targets and soak durations: establish baseline numbers during the benchmark/soak units, then set supported dataset, operation-rate, recovery-time, and storage-amplification ranges in docs before any production label.
- Exact release label names: `alpha`, `limited-production`, `rc`, and `production` are planning labels; final docs can choose shorter names.

## High-Level Technical Design

> *This illustrates the intended approach and is directional guidance for review, not implementation specification. The implementing agent should treat it as context, not code to reproduce.*

```mermaid
flowchart TD
    App["Application using public nurl-db API"] --> Env["Environment"]
    Env --> Lock["Environment owner lock + manifest"]
    Env --> Engine["PageV2 engine"]

    Engine --> Txn["Transaction + read/write gate"]
    Engine --> WAL["WAL and LSN manager"]
    Engine --> Catalog["Catalog and durable root map"]
    Engine --> Btree["Production B+tree"]
    Btree --> Cache["Page cache + eviction"]
    Cache --> PageFile["Page file + free/overflow pages"]

    WAL --> Recovery["Recovery"]
    Catalog --> Recovery
    PageFile --> Recovery

    Engine --> Ops["verify / backup / salvage / stats"]
    Engine --> Tests["fault / fuzz / crash / soak gates"]
```

```mermaid
sequenceDiagram
    participant Txn as Commit Path
    participant WAL
    participant Cache as Page Cache
    participant PageFile
    participant Ckpt as Checkpoint Record
    participant Recovery

    Txn->>WAL: append commit boundary
    WAL-->>Txn: durable in Sync mode
    Txn->>Cache: publish committed writes to dirty page versions
    Cache->>PageFile: flush pages selected for checkpoint
    PageFile-->>Cache: synced page versions
    Cache->>Ckpt: root map references only synced pages
    Ckpt->>WAL: append + sync checkpoint metadata
    Recovery->>Ckpt: load newest valid checkpoint
    Recovery->>PageFile: validate page-file identity and roots
    Recovery->>WAL: replay only records after checkpoint
```

```mermaid
stateDiagram-v2
    [*] --> Experimental: current PageV2
    Experimental --> LimitedProductionCandidate: correctness + ops gates pass
    LimitedProductionCandidate --> ProductionRC: soak + benchmark + docs gates pass
    ProductionRC --> DefaultCandidate: migration/default-switch review
    DefaultCandidate --> ProductionDefault: explicit release decision
```

## Implementation Units

- [x] **Unit 1: Production Contract, Environment Lock, and Manifest**

**Goal:** Define and enforce the production profile before deeper engine changes make unsafe usage harder to unwind.

**Requirements:** R1, R3, R4, R9, R11

**Dependencies:** Completed `docs/plans/2026-05-20-001-feat-production-v2-page-engine-beta-plan.md`

**Files:**
- Create: `src/env_lock.nu`
- Create: `src/manifest.nu`
- Modify: `src/env.nu`
- Modify: `src/config.nu`
- Modify: `src/errors.nu`
- Modify: `src/db.nu`
- Modify (conditional on owner-lock primitive): `nurl-repo/stdlib/runtime.c`
- Modify (conditional on owner-lock primitive): `nurl-repo/stdlib/std/fs.nu`
- Test: `tests/env_lock_test.nu`
- Test: `tests/manifest_test.nu`
- Test: `tests/page_production_contract_test.nu`
- Modify: `README.md`
- Modify: `docs/production-v2.md`
- Create: `docs/production-readiness.md`

**Approach:**
- Add a durable environment manifest that records package format version, selected engine, page size, durability profile, clean/dirty shutdown marker, and compatibility flags.
- Add a production profile check that refuses unsupported combinations for production mode, such as `PageV2` with `NoSync` when the caller asks for production guarantees.
- Enforce single-owner environment access outside the process. Prefer a portable lock primitive if NURL can expose one cleanly; otherwise use an atomic lock-directory or exclusive-create protocol with stale-lock diagnostics rather than silent override.
- Keep the existing process-local open registry; the external lock complements it.
- Make lock acquisition and manifest validation order explicit: acquire ownership first, validate manifest second, then open mutable storage files. Failed opens must release ownership unless recovery deliberately leaves the environment marked dirty for the next owner.
- Include a recovery-required marker so a process crash during checkpoint, cleaner, backup, or close can be distinguished from a clean shutdown.
- Document exactly what "limited production candidate" means and what remains unsupported.

**Execution note:** Characterization-first for current `env_open`/`env_close` behavior, then add the lock and manifest path.

**Patterns to follow:**
- `src/env.nu` same-process registry and child-handle lifecycle.
- `docs/production-v2.md` guarantee/non-goal style.
- `nurl-repo/stdlib/std/fs.nu` durable primitive wrapper style if runtime support is needed.

**Test scenarios:**
- Opening an environment creates or validates a manifest and owner lock.
- Reopening after clean close succeeds and clears/reacquires the lock correctly.
- A second process or simulated second owner cannot open the same environment while the first owner is live.
- Unsupported production profile combinations fail with explicit errors.
- Manifest format mismatch fails readably without touching data files.
- A crash-dirty manifest reopens through recovery and becomes clean only after successful recovery/close.
- A failed open releases the owner lock when no storage mutation occurred.

**Verification:**
- Production mode cannot accidentally run under an unsupported durability or engine profile.
- Single-owner enforcement is no longer only process-local.

- [x] **Unit 2: Authoritative Page-File Recovery and Format Versioning**

**Goal:** Make page files and checkpoint root maps the durable storage authority instead of relying on full snapshot entries embedded in checkpoint payloads.

**Requirements:** R2, R3, R6, R8, R11

**Dependencies:** Unit 1

**Files:**
- Modify: `src/page_format.nu`
- Modify: `src/page_file.nu`
- Modify: `src/page_catalog.nu`
- Modify: `src/page_recovery.nu`
- Modify: `src/log.nu`
- Modify: `src/format.nu`
- Modify: `docs/page-format.md`
- Modify: `docs/format.md`
- Test: `tests/page_file_recovery_test.nu`
- Test: `tests/page_checkpoint_rootmap_test.nu`
- Test: `tests/page_recovery_corruption_test.nu`
- Test: `tests/page_format_compat_test.nu`

**Approach:**
- Version the page/checkpoint metadata so the current snapshot-assisted format remains recognizable but the production path can publish root maps, next-page IDs, allocation state, and page-file identity as first-class durable metadata.
- Recovery loads the newest valid checkpoint, validates referenced page roots, validates page checksums and page LSN boundaries, then replays WAL records after the checkpoint.
- Treat incomplete tail records as recoverable only at the physical tail. Treat corrupt committed records before the tail as database corruption requiring salvage/verify paths.
- Add page-file identity checks so an `.ndb` log cannot accidentally be paired with an unrelated `pages-v2.ndp`.
- Define checkpoint publication as a two-part invariant: every root in the checkpoint must reference only synced page versions, and every WAL record needed to interpret those roots must be at or before the checkpoint's durable LSN.
- Keep a compatibility bridge for the current experimental snapshot payload only as an explicit migration or rejection path. Do not let recovery silently choose snapshot entries when page-file validation fails.
- Preserve clean-room package-owned format docs and explicit compatibility rules.

**Patterns to follow:**
- `src/log.nu` scan metadata and tail-truncation rules.
- `src/page_recovery.nu` checkpoint-first replay structure.
- `docs/page-format.md` magic/version/checksum documentation.

**Test scenarios:**
- Recovery succeeds from page files and root maps without checkpoint snapshot entries.
- Mismatched page file identity fails before replay mutates state.
- Missing root page, bad root checksum, bad page ID, unsupported page version, and page LSN beyond the checkpoint boundary fail deterministically.
- Post-checkpoint committed WAL records are redone; uncommitted records remain invisible.
- Legacy experimental checkpoint payloads either migrate or fail with a documented compatibility error.
- Checkpoint metadata that references an unsynced or missing page is rejected as corruption, not repaired silently.

**Verification:**
- The page file can stand as the durable tree body, with WAL replay applying only the required delta after a checkpoint.
- Format compatibility and failure behavior are documented before the production label changes.

- [x] **Unit 3: Production B+tree Structure and Page Allocation**

**Goal:** Replace the current minimal single-level page-backed ordered index with a production-capable B+tree core.

**Requirements:** R2, R6, R7, R8

**Dependencies:** Unit 2

**Files:**
- Modify: `src/page_btree.nu`
- Modify: `src/page_cursor.nu`
- Modify: `src/page_cache.nu`
- Create: `src/page_alloc.nu`
- Modify: `src/page_format.nu`
- Modify: `src/errors.nu`
- Test: `tests/page_btree_multilevel_test.nu`
- Test: `tests/page_btree_cow_update_test.nu`
- Test: `tests/page_btree_cow_insert_delete_test.nu`
- Test: `tests/page_btree_cow_delete_collapse_test.nu`
- Test: `tests/page_btree_leaf_merge_test.nu`
- Test: `tests/page_btree_leaf_redistribute_test.nu`
- Test: `tests/page_btree_internal_rebalance_test.nu`
- Test: `tests/page_btree_space_policy_test.nu`
- Test: `tests/page_btree_cow_split_test.nu`
- Test: `tests/page_btree_delete_test.nu`
- Test: `tests/page_alloc_test.nu`
- Test: `tests/page_cursor_stability_test.nu`
- Test: `tests/page_structural_verify_test.nu`
- Test: `tests/page_multi_database_test.nu`
- Test: `tests/page_catalog_verify_test.nu`
- Test: `tests/page_checkpoint_preflight_test.nu`
- Test: `tests/page_freelist_checkpoint_test.nu`

**Approach:**
- Add real multi-level internal pages and split propagation beyond the current root-split milestone.
- Add page allocation metadata and free-page reuse. Deleted pages must not become reachable from a published root until they are safely reallocated under WAL/checkpoint rules.
- Add deletion behavior that is structurally safe. Full merge/rebalance can land incrementally, but cursor order and root validity must remain correct after deletes and updates.
- Add overflow or large-value pages so the production profile has a documented key/value size story rather than only `DbPageTooLarge`.
- Add structural verification helpers that walk roots, internal separators, leaf ordering, page IDs, free-list invariants, and overflow chains.
- Define copy-on-write versus in-place update boundaries before enabling free-page reuse. If a page can be visible to an active reader or a checkpoint root, replacement must create a new safe version or be blocked by the read/write gate.

**Progress note:** Multi-level pages, overflow chains, environment-scoped page allocation across named databases, recovery-enforced catalog structural verification, checkpoint structural preflight, checkpoint-published free-page reuse, copy-on-write point updates, no-split inserts, split propagation, non-empty deletes, empty-leaf collapse, root-only compression, conservative leaf/internal sibling merge/redistribution, child-height verification, and no-mergeable-sibling space policy verification have landed. Unit 3 is complete for the production-readiness plan; cleaner-integrated compaction belongs to Unit 5 and final performance behavior belongs to Unit 8.

**Execution note:** Test-first around structural invariants. B+tree changes can appear correct under small examples while violating recovery or cursor invariants.

**Patterns to follow:**
- `src/page_btree.nu` byte-key ordering helpers and ownership/freeing discipline.
- `src/page_format.nu` encode/decode validation.
- `tests/page_btree_split_test.nu` existing split characterization.

**Test scenarios:**
- Inserts create trees deeper than two levels while preserving sorted traversal.
- Updates replace values without duplicating keys.
- Deletes preserve lookup/cursor correctness across leaf and internal boundary cases.
- Free pages are reused only after safe publication rules allow it.
- Large values round-trip through overflow pages and fail safely when limits are exceeded.
- Structural verify catches broken child ordering, unreachable roots, duplicate page IDs, invalid overflow chains, and free-list corruption.

**Verification:**
- `PageV2` no longer depends on rebuild-first or single-level assumptions for ordered storage.
- Structural verification becomes reusable by recovery, tests, and operational `verify`.

- [x] **Unit 4: Transaction Isolation, Reader Stability, and Error Semantics**

**Goal:** Strengthen concurrency semantics enough for the supported single-owner production profile and make all transaction failure paths explicit.

**Requirements:** R2, R3, R5, R8, R9

**Dependencies:** Unit 3

**Files:**
- Modify: `src/env.nu`
- Modify: `src/lock.nu`
- Modify: `src/txn.nu`
- Modify: `src/page_cache.nu`
- Modify: `src/page_cursor.nu`
- Modify: `src/errors.nu`
- Test: `tests/page_txn_isolation_test.nu`
- Test: `tests/page_close_failure_test.nu`
- Test: `tests/page_reader_stability_test.nu`
- Test: `tests/page_lock_wait_test.nu`
- Test: `tests/page_txn_apply_failure_test.nu`
- Test: `tests/page_txn_failure_test.nu`
- Modify: `docs/production-v2.md`

**Approach:**
- Preserve a conservative single-writer model but make reader stability precise: cursors/readers see a stable snapshot or a documented read epoch, not mutable in-flight page state.
- Keep no-wait conflict behavior for the limited-production profile. Bounded waits/timeouts and deadlock handling are future concurrency work, not part of this release gate.
- Ensure commit failure, page application failure, checkpoint failure, and close failure leave transactions, locks, dirty pages, and handles in a recoverable state.
- Make autocommit and explicit transaction semantics identical from a durability and visibility perspective.
- Define when a committed write becomes visible to new readers relative to WAL sync and page-cache application. A reader must never observe data from a commit whose durable boundary failed.
- Keep transaction state transitions documented enough for verify/fault tests to classify active, committed-visible, aborted, failed-closed, and recovered states.
- Keep room for full serializable or MVCC later without claiming it now.

**Progress note:** Complete. Commit append failure cleanup has landed for `PageV2`: a failed commit append now closes the transaction, releases record locks, discards private writes, leaves the visible tree unchanged, and is covered by `tests/page_txn_failure_test.nu`. Public `PageV2` commits now acquire affected writer gates before appending the commit record; a live snapshot cursor causes `DbLockConflict` before the durable commit boundary and is covered by `tests/page_reader_stability_test.nu`. Commit sync failure after append is now classified as `DbDurabilityAmbiguous`; the transaction closes, applies to the live tree for process-restart consistency, and is covered by `tests/page_txn_sync_failure_test.nu`. Page apply failure after a visible commit record is now classified as `DbRecoveryRequired`; the transaction closes, locks are released, mutating APIs are blocked until reopen, and WAL recovery replays the committed record, covered by `tests/page_txn_apply_failure_test.nu`. Close failure behavior is covered by `tests/page_close_failure_test.nu`: failed `env_close` keeps the handle, registry, and owner lock live until retry succeeds. No-wait record lock behavior is covered by `tests/page_lock_wait_test.nu`, and the current latest-visible transaction read model plus read-your-writes overlay is covered by `tests/page_txn_isolation_test.nu`.

**Patterns to follow:**
- Existing no-wait lock discipline in `src/lock.nu`.
- Existing append-failure transaction cleanup behavior in `src/env.nu`.
- Existing cursor read-slot lifecycle in `src/page_cursor.nu`.

**Test scenarios:**
- A reader/cursor remains stable while a writer commits later changes.
- A writer cannot modify pages visible to an active reader unless copy/versioning semantics make that safe.
- Conflicting transactions fail deterministically according to the documented no-wait policy.
- Commit append failure, commit sync failure, page apply failure, and close failure release or preserve resources according to the documented state machine.
- Autocommit writes have the same crash and visibility behavior as explicit transaction commit.

**Verification:**
- The supported isolation model is strong enough to document without "experimental" caveats for the limited production profile.
- Transaction failure paths are recoverable and covered by deterministic tests.

- [x] **Unit 5: WAL, Checkpoint, Cleaner, and Space Reclamation Hardening**

**Goal:** Make log retention and disk-space behavior safe and bounded enough for production workloads.

**Requirements:** R3, R6, R8, R9

**Dependencies:** Units 2-4

**Files:**
- Modify: `src/log.nu`
- Modify: `src/cleaner.nu`
- Modify: `src/page_catalog.nu`
- Modify: `src/page_recovery.nu`
- Modify: `src/page_alloc.nu`
- Create: `src/page_cleaner.nu`
- Test: `tests/page_checkpoint_retention_test.nu`
- Test: `tests/page_cleaner_test.nu`
- Test: `tests/page_space_reuse_test.nu`
- Test: `tests/page_log_archive_test.nu`
- Modify: `docs/architecture.md`
- Modify: `docs/production-v2.md`

**Approach:**
- Define the checkpoint safety boundary in terms of the newest durable root map, oldest active reader/transaction, and the WAL LSN needed for recovery.
- Retire WAL files only when recovery can succeed from the checkpoint plus remaining logs.
- Connect page free-list reuse and cleaner behavior to checkpoint publication so unreachable pages and obsolete log files are not reused or deleted too early.
- Add utilization/stats reporting for page file bytes, free pages, overflow bytes, WAL bytes, checkpoint age, and retained log files.
- Introduce a cleaner preflight that runs the same root/page/log reachability checks as verify before deleting WAL files or reusing pages.
- Model cleaner interruption explicitly: after a crash during cleanup, recovery must accept either the pre-clean state or the post-clean state, never require both.
- Keep cleaner operations explicit at first. Background daemons can remain out of scope until the correctness model is proven.

**Patterns to follow:**
- Existing conservative `env_clean` and `cleaner_retire_before_checkpoint_lsn` safety boundary.
- `LogScanResult` file metadata reuse from `src/log.nu`.
- Berkeley DB-style separation of access method, logging, and checkpoint safety concepts, without copying format or implementation.

**Test scenarios:**
- WAL files before the safe checkpoint boundary are retired; files at or after the boundary are retained.
- Active readers/transactions prevent cleanup that would invalidate their view.
- Repeated update/delete/checkpoint/clean cycles keep data recoverable.
- Free-page reuse does not resurrect deleted data or break structural verify.
- Cleaner interruption leaves both old and new recovery paths valid.

**Verification:**
- Long-running update/delete workloads do not grow storage without bound under documented cleaner/checkpoint operation.
- Cleanup never deletes the only recovery boundary.

**Progress note:** Complete for the production-readiness plan. `PageV2` now routes `env_clean` through `src/page_cleaner.nu`, which verifies the live catalog, validates the latest page-checkpoint boundary, runs recovery preflight from the durable root map/page file plus WAL, then delegates to conservative file-granular WAL retirement. `RecoveryInfo` recognizes page checkpoints, cleaner stats report retained WAL files, checkpoint file, page-file bytes, and free/retired page counts, and `fault_cleaner_delete` models interrupted log retirement. Added coverage in `tests/page_checkpoint_retention_test.nu`, `tests/page_cleaner_test.nu`, `tests/page_space_reuse_test.nu`, and `tests/page_log_archive_test.nu`. Record-level compaction and numeric space-amplification targets remain Unit 8/release-gate work.

- [x] **Unit 6: Deterministic Fault Matrix, Fuzzing, and Crash Soak Gates**

**Goal:** Turn current fault tests into a production release gate with model-based correctness and repeatable long-run evidence.

**Requirements:** R2, R3, R8, R10

**Dependencies:** Units 2-5

**Files:**
- Modify: `src/fault.nu`
- Modify: `src/errors.nu`
- Modify: `tests/fault_injection_test.nu`
- Modify: `tests/page_crash_matrix_test.nu`
- Modify: `tests/crash_worker.nu`
- Modify: `tests/run_crash_safety.sh`
- Create: `tests/page_model_oracle_test.nu`
- Create: `tests/page_randomized_ops_test.nu`
- Create: `tests/page_corruption_matrix_test.nu`
- Create: `tests/run_soak.sh`
- Create: `docs/test-matrix.md`

**Approach:**
- Expand deterministic fault points across WAL append/sync, page write/sync, checkpoint append/sync, manifest update, lock cleanup, tail truncate, cleaner retirement, backup, and close.
- Add a simple model oracle for ordered KV behavior and compare `PageV2` against it under randomized operation sequences.
- Keep the legacy engine as a differential reference where behavior overlaps, but do not make legacy limitations the production oracle.
- Add seed capture so every randomized failure is reproducible.
- Add long-running kill/reopen soak that validates durable commits, absent uncommitted writes, structural verify, and ordered cursor traversal after each reopen.
- Treat each random operation sequence as a history with expected durability classes: committed+synced, committed+unsynced under weak modes, aborted, failed-before-commit, and in-flight at crash. The oracle should compare only claims the selected durability mode actually makes.
- Store failing seeds, operation histories, and final verification categories in a small corpus so regressions can be replayed without rerunning the whole soak.

**Patterns to follow:**
- Existing test-only fault vocabulary in `src/fault.nu`.
- `tests/run_crash_safety.sh` import-root and worker pattern.
- `tests/engine_differential_test.nu` current cross-engine behavior checks.

**Test scenarios:**
- Every storage boundary fault leaves either the old durable state or the new committed state recoverable, never a mixed corrupt state.
- Random insert/update/delete/scan/transaction/checkpoint/clean/backup sequences match the model oracle.
- Corrupt page, corrupt WAL, mismatched manifest, truncated file, and wrong checkpoint cases classify into recoverable tail, hard corruption, or salvage path consistently.
- Reproducing a failing random seed produces the same failure path.

**Verification:**
- Production readiness requires deterministic matrix pass plus a documented soak duration and seed corpus.
- Failures produce actionable diagnostics instead of silent data loss.

**Progress note:** Complete for the production-readiness plan. The fault vocabulary now names WAL append/sync, page write/sync, checkpoint append/sync, recovery read, tail truncate, close, page flush, commit apply, cleaner delete, manifest write, lock cleanup, and a reserved backup point. Checkpoint sync and manifest write failures are wired into the storage path, lock cleanup can be faulted deterministically, and the fast suite covers the expanded matrix. Added model-oracle, randomized operation, and corruption-matrix tests in `tests/page_model_oracle_test.nu`, `tests/page_randomized_ops_test.nu`, and `tests/page_corruption_matrix_test.nu`. `tests/crash_worker.nu` now accepts reproducible seeds, `tests/run_crash_safety.sh` runs a named seed corpus, `tests/run_soak.sh` runs configurable randomized model plus crash-worker loops, and `docs/test-matrix.md` documents commands, seed controls, and coverage. The `backup` fault remains reserved until Unit 7 introduces a backup API.

- [x] **Unit 7: Operational Tools: Verify, Backup, Salvage, Metrics, and Diagnostics**

**Goal:** Add the operational surface needed to run an embedded DB in production and investigate failures without writing custom recovery scripts.

**Requirements:** R8, R9, R11

**Dependencies:** Units 2-6

**Files:**
- Create: `src/verify.nu`
- Create: `src/backup.nu`
- Create: `src/salvage.nu`
- Create: `src/stats.nu`
- Modify: `src/db.nu`
- Modify: `src/env.nu`
- Modify: `src/errors.nu`
- Test: `tests/verify_test.nu`
- Test: `tests/backup_restore_test.nu`
- Test: `tests/salvage_test.nu`
- Test: `tests/stats_test.nu`
- Create: `examples/verify.nu`
- Create: `examples/backup_restore.nu`
- Create: `docs/operations.md`
- Create: `docs/troubleshooting.md`

**Approach:**
- Add `verify` as a first-class operation that checks manifest, WAL, checkpoint root map, page file identity, B+tree structure, free-list/overflow chains, and cursor ordering.
- Add close-required backup semantics first. Online backup remains out of scope until the project can prove a stable backup boundary while writers are active.
- Add read-only salvage/inspection that can enumerate recoverable keys from the latest valid checkpoint/WAL path without mutating the environment.
- Add stats for page count, dirty pages, free pages, overflow pages, cache usage, WAL files/bytes, checkpoint age, cleaner eligibility, lock counts, and last recovery status.
- Improve error messages where production operators need to distinguish unsupported format, hard corruption, lock owner conflict, and recoverable tail truncation.
- Make backup produce a self-consistent manifest/log/page-file set from a closed or otherwise quiescent environment, and require restore verification before it can be called successful. A copied directory that cannot pass verify should be treated as a failed backup, not a degraded one.
- Keep salvage strictly read-only and best-effort. Salvage may recover records for export, but it must not rewrite the production environment in place.

**Patterns to follow:**
- SQLite's separate backup and integrity-check concepts as product references, not implementation sources.
- Existing `recovery_inspect_home` and cleaner utilization APIs for read-only inspection style.
- Existing public wrapper style in `src/db.nu`.

**Test scenarios:**
- Verify succeeds on a healthy database and fails on targeted structural corruptions.
- Backup/restore preserves logical state and passes verify.
- Salvage can report recoverable records from a database with a damaged tail or damaged non-root page without altering files.
- Stats reflect checkpoint, cleaner, and cache state after representative workloads.
- Diagnostics are stable enough for docs and tests to match error categories.

**Verification:**
- A production user has supported procedures for health checks, backups, restore validation, and failure triage.
- Operational commands do not weaken durability or mutate data unless explicitly documented.

**Progress note:** Complete for the production-readiness plan. Added `src/verify.nu`, `src/stats.nu`, `src/backup.nu`, and `src/salvage.nu` through the public umbrella import. `verify_home`/`env_verify` validate manifest, WAL, durable page-catalog recovery, tree/catalog structure, and the conservative space policy. `stats_home`/`env_stats` report WAL, checkpoint, page, cleaner, lock, handle, and recovery-required counters. `backup_home`/`restore_home` implement close-required copy-and-verify semantics for manifest/page/log files. `salvage_home` is read-only and can fall back to WAL-only replay when the page file is damaged. Added operational tests, examples, and docs in `tests/verify_test.nu`, `tests/backup_restore_test.nu`, `tests/salvage_test.nu`, `tests/stats_test.nu`, `examples/verify.nu`, `examples/backup_restore.nu`, `docs/operations.md`, and `docs/troubleshooting.md`.

- [x] **Unit 8: Performance Baselines, Compatibility Policy, and Production Release Gate**

**Goal:** Decide when `PageV2` can be used for limited production, then when it can become the default engine.

**Requirements:** R2, R9, R10, R11

**Dependencies:** Units 1-7

**Files:**
- Create: `tests/run_benchmarks.sh`
- Create: `tests/page_benchmark_worker.nu`
- Create: `docs/benchmarks.md`
- Create: `docs/compatibility.md`
- Create: `docs/release-gates.md`
- Modify: `docs/production-readiness.md`
- Modify: `docs/production-v2.md`
- Modify: `README.md`
- Modify: `nurl.toml`
- Modify: `src/config.nu`
- Test: `tests/default_engine_policy_test.nu`
- Test: `tests/compatibility_policy_test.nu`

**Approach:**
- Establish benchmark baselines for point get, put, update, delete, ordered scan, transaction batches, checkpoint, recovery time, backup, verify, and cleaner/storage amplification.
- Define supported dataset and record-size ranges for the limited production candidate. Do not claim GB-scale support until benchmark and soak evidence matches that claim.
- Add compatibility docs covering manifest versions, WAL versions, page format versions, upgrade behavior, unsupported downgrade behavior, and backup-before-upgrade guidance.
- Add release gates with explicit pass/fail criteria: deterministic fault matrix, randomized model tests, crash soak, verify/backup/restore, review findings, docs, benchmarks, and clean-room statement.
- Keep the default engine as legacy until these gates pass. Changing the default should be a separate, small, reviewable unit or follow-up plan.
- Split release gates into at least two named profiles: limited production opt-in and default engine candidate. The default candidate must require stronger evidence than the first opt-in profile, especially around upgrades, benchmarks, and operator docs.

**Execution note:** Do not tune before correctness gates pass. Benchmarks are for bounding support claims first, optimization second.

**Patterns to follow:**
- `docs/production-v2.md` for precise supported/unsupported language.
- `tests/run_tests.sh` and `tests/run_crash_safety.sh` for script layout and import-root handling.
- `compound-engineering.local.md` review priorities: data safety, log/recovery correctness, cleaner safety, ownership/lifetime issues, and honest documentation.

**Test scenarios:**
- Release gate docs match executable test/verification categories.
- Compatibility tests reject unsupported format combinations readably.
- Benchmark output records workload parameters alongside results.
- Default engine policy remains legacy until the production-default decision is made.

**Verification:**
- The repository can point to a concrete production-readiness checklist rather than a vague maturity claim.
- `PageV2` can be promoted only within the documented supported profile.

**Progress note:** Complete for the production-readiness plan. Added executable benchmark support in `tests/page_benchmark_worker.nu` and `tests/run_benchmarks.sh`, with the current local baseline captured in `docs/benchmarks.md`. Added `docs/compatibility.md` for package-owned manifest/WAL/page/checkpoint compatibility and `docs/release-gates.md` for the named limited-production and default-engine candidate profiles. Added `tests/default_engine_policy_test.nu` to keep the default engine as legacy and `tests/compatibility_policy_test.nu` to validate current format constants and manifest mismatch behavior. Updated `nurl.toml`, `src/config.nu`, `README.md`, `docs/production-v2.md`, and `docs/production-readiness.md` to name `page-v2-limited-production-2026-05`, document workload bounds, and keep default promotion as a separate future decision.

## System-Wide Impact

- **Interaction graph:** Public API calls in `src/env.nu`, `src/cursor.nu`, and `src/bind.nu` must preserve semantics while `PageV2` internals change. Recovery, cleaner, backup, verify, and stats all read the same manifest/root/WAL/page-file state and must not invent separate truth sources.
- **Error propagation:** Storage, lock, format, corruption, unsupported-version, and production-profile errors must remain package-owned `NurlDbErr` categories. Operators need stable categories even if message text changes.
- **State lifecycle risks:** The riskiest transitions are commit success after WAL sync but before page application, checkpoint root publication, cleaner file retirement, free-page reuse, environment close after partial failure, and backup during writes.
- **Compatibility lifecycle:** Manifest, WAL, page file, checkpoint payload, free-list, and overflow-page versions must advance together or fail loudly. Mixed-version success is a data-loss risk unless a migration path is explicitly tested.
- **Operational handoffs:** Verify, backup, salvage, stats, cleaner, and recovery must share the same classification vocabulary: healthy, recoverable tail, needs recovery, hard corruption, unsupported version, owner conflict, and salvage-only.
- **API surface parity:** Raw byte APIs, string/int bindings, autocommit, explicit transactions, cursors, checkpoint, clean, and close all need `PageV2` parity or explicit unsupported errors.
- **Integration coverage:** Unit tests alone cannot prove this. The release gate needs cross-layer recovery tests that combine writes, transactions, checkpoint, cleaner, backup, crash, reopen, verify, and cursor scans.

## Risks & Dependencies

- **NURL runtime file-lock support may be thin:** Production single-owner enforcement may require a small `nurl-repo` runtime addition. Mitigation: keep the primitive narrow, test lock acquire/release/failure independently, and document stale-lock recovery.
- **Page format churn can strand test data:** Use explicit format versions, compatibility errors, and backup-before-upgrade docs before writing new layouts.
- **B+tree complexity can hide corruption:** Structural verify and model-based random tests should land with the B+tree changes, not after them.
- **Snapshot removal can expose recovery bugs:** Transition from snapshot-assisted checkpoints to page-file-root recovery should keep compatibility tests and targeted corruption tests close.
- **Cleaner/free-list bugs can lose data:** Treat space reclamation as a safety feature with conservative gating, cleaner preflight, and crash-interruption tests.
- **Backup can provide false confidence:** A backup that copies files without a stable recovery boundary can be worse than no backup. Mitigation: ship close-required backup first and require restore+verify tests before documenting any online backup mode.
- **Performance work can destabilize correctness:** Benchmarks should bound support claims before optimization. Do not introduce eviction, batching, or background cleanup that bypasses established recovery gates.
- **Production language can outrun evidence:** Docs must stay honest. Limited production support should name exact durability mode, engine, workload, and unsupported features.

## Alternative Approaches Considered

- **Declare current `PageV2` production-ready after more tests:** Rejected because current docs and design still rely on experimental snapshot-assisted recovery, minimal B+tree structure, no external owner lock, and no operations surface.
- **Jump directly to full Berkeley DB JE-style no-overwrite cleaner:** Rejected for this stage. The project chose a hybrid page-file plus WAL path; production readiness should harden that path before considering a JE-like cleaner.
- **Replace legacy engine immediately:** Rejected. The legacy engine remains useful for differential tests and as a stable default while `PageV2` earns trust.
- **Build HA/replication now:** Rejected. The single-node storage engine must be trustworthy before replication can usefully multiply it.

## Success Metrics

- `PageV2` has a documented limited-production profile that no longer says experimental for that profile.
- `Sync` commit, checkpoint, recovery, cleaner, backup, and verify semantics are each covered by deterministic fault tests.
- Randomized model tests and kill/reopen soak run with captured seeds and no invariant violations for the documented gate duration.
- Verify passes after representative workloads, after backup/restore, and after clean reopen.
- Backup/restore can recreate a logically equivalent environment and pass verify.
- Storage growth under update/delete/checkpoint/clean workloads is bounded by documented amplification targets.
- Mixed manifest/WAL/page-file versions either migrate through a tested path or fail before mutation.
- A limited-production release candidate has at least one clean external review focused on data integrity, recovery, and operations.
- All P1/P2 review findings for data safety, recovery, ownership, and cleaner behavior are resolved before a production label is applied.

## Phased Delivery

### Phase 1: Safety Floor

Land Unit 1 and Unit 2. The database should reject unsafe production configurations, enforce single-owner environment access across processes, and recover from page files/root maps rather than checkpoint snapshots as the durable truth.

### Phase 2: Storage Correctness

Land Unit 3 and Unit 4. The B+tree and transaction/concurrency model become strong enough to support real ordered KV workloads without relying on alpha shortcuts.

### Phase 3: Space and Failure Hardening

Land Unit 5 and Unit 6. WAL retention, page reuse, cleaner safety, deterministic fault coverage, fuzzing, and crash soak become release gates.

### Phase 4: Operations and Release Candidate

Land Unit 7 and Unit 8. Operators get verify/backup/salvage/stats, and the project gets compatibility docs, benchmark baselines, production gates, and a decision point for limited production use.

## Documentation / Operational Notes

- `README.md` should continue to say "not production" until Units 1-8 pass the release gate. Then it should distinguish unsupported general production from the supported limited profile.
- `docs/production-v2.md` should evolve into the current support boundary; `docs/production-readiness.md` should track the checklist.
- `docs/operations.md` should explain backup, restore, verify, salvage, clean, checkpoint, lock recovery, and how to interpret errors.
- `docs/compatibility.md` should be written before format changes are promoted.
- Every production claim should name the required engine (`PageV2`), durability (`Sync`), ownership model (single owner), and workload bounds.

## Sources & References

- **Origin document:** [docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md](../brainstorms/2026-05-20-production-v2-page-engine-requirements.md)
- **Completed prerequisite plan:** [docs/plans/2026-05-20-001-feat-production-v2-page-engine-beta-plan.md](2026-05-20-001-feat-production-v2-page-engine-beta-plan.md)
- Related docs: [README.md](../../README.md), [docs/production-v2.md](../production-v2.md), [docs/page-format.md](../page-format.md), [docs/architecture.md](../architecture.md)
- Related code: [src/env.nu](../../src/env.nu), [src/log.nu](../../src/log.nu), [src/page_btree.nu](../../src/page_btree.nu), [src/page_catalog.nu](../../src/page_catalog.nu), [src/page_recovery.nu](../../src/page_recovery.nu), [src/page_cache.nu](../../src/page_cache.nu)
- Berkeley DB architecture: https://docs.oracle.com/database/bdb181/html/programmer_reference/arch.html
- Berkeley DB logging: https://docs.oracle.com/database/bdb181/html/programmer_reference/log.html
- Berkeley DB transactions: https://docs.oracle.com/database/bdb181/html/programmer_reference/txn.html
- Berkeley DB two-phase locking: https://docs.oracle.com/database/bdb181/html/programmer_reference/lock_twopl.html
- Berkeley DB recoverability: https://docs.oracle.com/database/bdb181/html/programmer_reference/transapp_reclimit.html
- SQLite Backup API: https://www.sqlite.org/backup.html
- SQLite integrity_check: https://www.sqlite.org/pragma.html#pragma_integrity_check
- SQLite corruption notes: https://www.sqlite.org/howtocorrupt.html
- SQLite testing: https://www.sqlite.org/testing.html
