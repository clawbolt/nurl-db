---
title: refactor: Systemically Reorganize nurl-db
type: refactor
status: active
date: 2026-05-21
deepened: 2026-05-21
origin: docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md
---

# refactor: Systemically Reorganize nurl-db

## Overview

`nurl-db` has grown from a Berkeley DB-inspired prototype into a database package with two engines, a PageV2 limited-production candidate, WAL, page files, checkpoints, recovery, cleaner retention, transactions, operational tools, release gates, and a 50x logical-case coverage profile. The next risk is no longer one missing storage feature. It is project-level maintainability inside the `nurl-db` package: state ownership is spread across large modules, invariants are mostly implicit, operational surfaces grew alongside internals, and tests are broad but increasingly repetitive.

This is a **systemic refactor plan for `nurl-db` only**. It is broader than splitting `src/page_btree.nu`, but it is not a workspace-wide or NURL-language refactor. `nurl-repo/` is treated as an external dependency provider for the existing durable file primitives. Compiler, runtime, or stdlib changes are out of scope; if implementation discovers a separate support bug, spin it out as its own prerequisite plan.

The refactor preserves behavior first: public APIs, current file formats, limited-production profile semantics, legacy default engine, recovery guarantees, cleaner behavior, operational tools, and release gates must remain intact. The intended result is a database package with clearer subsystem boundaries, explicit invariant ownership, lower-risk future feature work, and tests organized around reusable evidence rather than duplicated boilerplate.

All paths in this plan are relative to the `nurl-db/` package root unless explicitly stated otherwise.

Deepening note: this plan is high-risk because it touches persistent-state authority, recovery behavior, and production release evidence. The strengthened sections below bias toward single-source-of-truth ownership, characterization-first movement, and gate-driven sequencing rather than broad cleanup.

## Problem Frame

The origin requirements set the production direction: single-owner embedded ordered KV, explicit PageV2 opt-in, `Sync` durability for production, page-cache B+tree plus WAL, deterministic fault injection, crash/reopen validation, clean-room ownership, and compatibility boundaries. The production-readiness and 50x coverage plans then added substantial behavior and evidence.

That progress created a good safety net, but it also left systemic architectural debt:

- `src/env.nu` is both public facade and internal orchestrator for lifecycle, process registry, owner lock, manifest, production profile validation, engine dispatch, transaction commit, PageV2 writer gates, checkpoint, cleaner, and close behavior.
- `src/page_btree.nu` combines page/value codecs, overflow chains, page loading, tree descent, copy-on-write mutation, split propagation, delete collapse, sibling rebalance, page collection, verification, and public B+tree functions.
- `src/page_catalog.nu` combines named database catalog state, root-map payload versions, allocator/free-list state, checkpoint publication, page-file flush, root-map recovery, and catalog verification.
- Some boundary modules exist by name but not by ownership: `src/manifest.nu`, `src/env_lock.nu`, and `src/page_engine.nu` are still too thin relative to the responsibilities they imply.
- Operational tools (`verify`, `stats`, `backup`, `salvage`, cleaner, recovery inspection) need a shared view of manifest/WAL/page/catalog truth, but that authority is not documented as a first-class architecture.
- Tests now cover many cases, but each family often repeats environment setup, production config, cleanup, model assertions, and case-ledger plumbing.
- Docs describe the current behavior well, but the architecture map lags behind the real subsystem shape.

The goal is to reorganize `nurl-db` as a database package, not merely to reduce line counts. The refactor should make it obvious which module owns each durable fact, each runtime invariant, each error classification, and each release-gate responsibility.

## Requirements Trace

- R1. Preserve the public `Environment`, `Database`, `Transaction`, `Cursor`, binding helpers, operational helpers, and explicit `StorageEngine { PageV2 }` selection semantics.
- R2. Preserve the default engine policy: legacy remains default; `PageV2` remains explicit opt-in and limited-production only under the documented profile.
- R3. Preserve current on-disk compatibility: WAL record formats, page format, checkpoint/root-map payload handling, manifest semantics, and recovery behavior must not change as part of refactoring.
- R4. Preserve PageV2 limited-production guarantees: `Sync` durability, owner lock, manifest validation, runtime profile bounds, no-wait conflicts, recovery-required handling, cleaner preflight, and release gates.
- R5. Establish explicit package-level subsystem ownership for lifecycle, configuration/profile, manifest/lock, engine dispatch, transaction runtime, storage kernel, recovery/checkpoint/cleaner, operations, and tests.
- R6. Reduce concentration in `src/env.nu`, `src/page_btree.nu`, and `src/page_catalog.nu` by moving cohesive responsibilities behind stable internal APIs.
- R7. Consolidate test infrastructure while preserving the 50x logical-case ledger, deterministic fault matrices, crash/soak/benchmark gates, and release evidence.
- R8. Keep clean-room Berkeley DB/JE language intact and avoid compatibility claims.
- R9. Make each refactor unit independently reviewable and revertible, with characterization tests in place before movement.
- R10. For every durable or process-lifetime fact, identify one owning module and the consumer modules that must use it instead of duplicating parsing, replay, or validation logic.

## Scope Boundaries

- No public API redesign.
- No default-engine promotion.
- No new storage feature work such as MVCC, HA/replication, online backup, record-level cleaner compaction, broad performance claims, or larger production bounds.
- No intentional WAL/page/checkpoint/manifest format bump.
- No weakening of release gates, docs warnings, coverage floors, or failure classification.
- No NURL compiler/runtime/stdlib refactor in this plan. If `nurl-repo/` needs a support fix, make it a separate small prerequisite.
- No wholesale rewrite of `nurl-db`. This is a staged behavior-preserving reorganization around the existing implementation.
- If a unit appears to require a public API, production-profile, or format change, stop that unit and create a separate decision plan instead of folding the behavior change into the refactor.

## Context & Research

### Current Package Shape

- `src/db.nu`: package umbrella and public import surface.
- `src/config.nu`, `src/errors.nu`: public configuration/error vocabulary and production profile names.
- `src/env.nu`: largest package-level orchestrator and main systemic refactor target.
- `src/engine.nu`, `src/page_engine.nu`: current engine selection boundaries; `page_engine.nu` is too thin for the PageV2 surface.
- `src/manifest.nu`, `src/env_lock.nu`: named lifecycle boundaries that need to own the behavior currently concentrated elsewhere.
- `src/log.nu`, `src/format.nu`, `src/recovery.nu`, `src/cleaner.nu`: legacy/WAL and shared recovery/cleaning support.
- `src/page_format.nu`, `src/page_file.nu`, `src/page_cache.nu`, `src/page_alloc.nu`: lower-level PageV2 primitives that should stay stable while higher layers move.
- `src/page_btree.nu`: largest PageV2 storage-kernel module and second systemic refactor target.
- `src/page_catalog.nu`, `src/page_recovery.nu`, `src/page_cleaner.nu`: catalog/checkpoint/recovery/cleaner cluster and third systemic refactor target.
- `src/verify.nu`, `src/stats.nu`, `src/backup.nu`, `src/salvage.nu`: operational tooling that should depend on shared internal inspection APIs rather than duplicate truth.
- `tests/run_tests.sh`, `tests/run_crash_safety.sh`, `tests/run_soak.sh`, `tests/run_benchmarks.sh`, `tests/run_coverage_matrix.sh`: release-gate runners.
- `tests/page_case_ledger.nu`, `tests/page_test_profiles.nu`: beginning of shared test infrastructure.

Local size scan highlights concentration:

- `src/page_btree.nu`: about 3,775 lines
- `src/env.nu`: about 1,686 lines
- `src/page_catalog.nu`: about 890 lines
- `src/log.nu`: about 596 lines
- `tests/`: about 15,900 lines across NURL and shell tests

### Related Plans and Docs

- Origin requirements: `docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md`
- Production-readiness plan: `docs/plans/2026-05-20-002-feat-pagev2-production-readiness-beta-plan.md`
- 50x coverage plan: `docs/plans/2026-05-21-001-feat-pagev2-50x-test-coverage-beta-plan.md`
- Current architecture docs: `docs/architecture.md`, `docs/production-v2.md`, `docs/release-gates.md`, `docs/test-coverage-50x.md`, `docs/operations.md`, `docs/troubleshooting.md`
- Workspace synthesis: `../berkeley-db-research.md`

### Institutional Learnings

No `docs/solutions/` directory or `docs/solutions/patterns/critical-patterns.md` exists in this repository, so there are no local institutional learnings to carry forward.

No new external web research is needed for this plan. The problem is internal architecture and evidence organization inside `nurl-db`.

## Key Technical Decisions

- **Behavior first, movement second.** Add/refine characterization contracts before moving code. Existing release gates remain the authority after each unit. This is safer than "clean as we go" because the work touches recovery and production-profile semantics where a small refactor bug can masquerade as a harmless organization change.
- **Package architecture, not language architecture.** `nurl-db` should become cleaner internally without pulling more database concerns into `nurl-repo`. The alternative, moving more support into the language checkout, would blur the package boundary that earlier plans deliberately established.
- **Keep `src/db.nu` stable.** It remains the umbrella import; internal files may change, but user imports should not. This preserves the package contract and keeps the refactor review focused on internals rather than accidental API churn.
- **Keep `src/env.nu` as facade, not owner of everything.** It should orchestrate public calls and delegate lifecycle, engine, transaction, and operational details. A full replacement of the environment facade would be too risky because nearly every test, example, and operational helper crosses it.
- **Create subsystem APIs around durable truth.** Manifest, WAL, page file, root map, catalog, and checkpoint need clear ownership so recovery, verify, backup, cleaner, and stats agree. This rejects parallel "just parse what we need" helper logic in operational modules, which is a common source of drift in storage systems.
- **Split storage kernel by invariants.** PageV2 B+tree modules should map to types/codecs, overflow, read paths, mutation, delete/rebalance, verification, and page-id collection. This is preferable to splitting by line count because reviewers can reason about one invariant family at a time.
- **Make test infrastructure part of the refactor.** Broad coverage is now a project asset; helper extraction should keep evidence visible rather than hiding cases. The goal is less duplicated setup, not fewer explicit scenarios.
- **Respect NURL compiler/import constraints.** If extraction creates import cycles or compiler strain, split in narrower slices and document the temporary boundary. The refactor should bend around language constraints instead of forcing brittle module graphs.

## Open Questions

### Resolved During Planning

- Should this refactor target the entire workspace? No. It targets `nurl-db` only.
- Should this be merely a large-file split? No. It is a systemic `nurl-db` refactor covering architecture, invariants, tests, docs, and release gates.
- Should public APIs or production claims change? No.
- Should on-disk formats change? No.
- Should this replace the production-readiness and 50x coverage plans? No. Those plans remain history and evidence; this is a follow-up refactor plan.

### Deferred to Implementation

- Exact internal module names after compile/import constraints are tested.
- Whether B+tree extraction should happen top-down from facade or bottom-up from codecs/helpers.
- Whether catalog/recovery/checkpoint extraction should happen before or after B+tree verification extraction.
- How much test helper consolidation can happen without making individual test cases less readable.
- Final size targets; readability and invariant ownership matter more than hitting a numeric line count.

## High-Level Technical Design

```mermaid
flowchart TD
    Public["src/db.nu public umbrella"] --> Env["env facade"]

    Env --> Lifecycle["lifecycle subsystem"]
    Env --> Dispatch["engine dispatch"]
    Env --> Txn["transaction runtime"]
    Env --> Ops["operations facade"]

    Lifecycle --> Registry["env_registry"]
    Lifecycle --> Lock["env_lock"]
    Lifecycle --> Manifest["manifest"]
    Lifecycle --> Profile["production profile"]

    Dispatch --> Legacy["legacy engine"]
    Dispatch --> Page["PageV2 engine"]

    Page --> Kernel["storage kernel"]
    Page --> Catalog["catalog / root map"]
    Page --> Recovery["checkpoint / recovery / cleaner"]

    Kernel --> Btree["btree facade"]
    Btree --> Codecs["types + codecs"]
    Btree --> Overflow["overflow"]
    Btree --> Reads["read paths"]
    Btree --> Mutations["COW mutations"]
    Btree --> Verify["verification"]

    Ops --> Inspect["shared inspection APIs"]
    Inspect --> Manifest
    Inspect --> Catalog
    Inspect --> Recovery
```

```mermaid
flowchart LR
    Contract["characterization contract"] --> Slice["move one subsystem"]
    Slice --> Gate["fast deterministic tests"]
    Gate --> Crash["affected crash / soak / benchmark gates"]
    Crash --> Docs["update architecture docs"]
    Docs --> Next["next subsystem"]
```

### Durable Authority Matrix

| Fact or invariant | Intended owner | Required consumers |
| --- | --- | --- |
| Process-local open registry | `env_registry` | `env_open`, `env_close`, lifecycle tests |
| Owner lock acquire/release state | `env_lock` | lifecycle, production open/close, stats |
| Manifest payload, exact parse, dirty/clean marker | `manifest` | open, close, verify, backup, restore, stats |
| Production profile and runtime bounds | `production_profile` | env open, database write/delete paths, docs/tests |
| Engine selection and recovery-required guard | `engine` / `page_engine` | public API facade, transaction runtime, operations |
| Transaction close/cleanup/failure classes | `txn_runtime` | legacy engine, PageV2 engine, lock tests |
| Page bytes and tree payload codecs | `page_btree_codec` | PageV2 read/mutation/recovery/verify |
| Overflow page chains | `page_overflow` | PageV2 mutation, recovery, verify, free-page collection |
| Root-map checkpoint payload | `page_checkpoint` | checkpoint, recovery, cleaner, verify, backup |
| Root-map plus WAL replay | `page_replay` | env reopen, verify, cleaner preflight, salvage |
| Cross-database page ownership | `page_catalog_verify` | recovery, checkpoint preflight, verify, cleaner |
| Read-only durable inspection | `page_inspect` | verify, stats, backup, salvage, cleaner |

Any implementation unit that creates a second owner for one of these facts should stop and either merge the logic into the intended owner or update this plan before proceeding.

## Phased Delivery

- **Phase A: Guard and lifecycle.** Units 1-3 create characterization coverage and move lifecycle/profile/engine dispatch out of the facade while preserving all public behavior.
- **Phase B: Storage authority.** Units 4-6 split PageV2 storage, catalog/replay, and transaction invariants. These are the highest-risk units and should keep changes narrow enough that failures can be localized.
- **Phase C: Evidence and docs.** Units 7-8 consolidate test runners/helpers and align documentation with the new boundaries. This happens after representative code movement so helpers follow real patterns rather than imagined ones.

## Implementation Units

- [x] **Unit 1: Establish Systemic Refactor Guardrails**

**Goal:** Create the package-level architecture map and characterization tests that protect behavior before systemic movement begins.

**Requirements:** R1, R2, R3, R4, R8, R9

**Dependencies:** None

**Files:**
- Create: `docs/refactor-architecture-map.md`
- Create: `tests/refactor_contract_test.nu`
- Modify: `docs/architecture.md`
- Modify: `docs/test-matrix.md`
- Modify: `docs/release-gates.md`

**Approach:**
- Document current subsystem ownership and target subsystem ownership for lifecycle, engines, PageV2 storage, recovery/cleaner, operations, and tests.
- Include the durable authority matrix from this plan in the architecture map, with one owner per fact and named consumers.
- Add a contract test that proves the refactor baseline: legacy remains default, PageV2 opt-in works, production profile guard remains enforced, checkpoint/reopen still works, recovery-required behavior remains visible, and public umbrella imports still expose the same APIs.
- Add a release-gate note that every refactor unit must pass the fast test suite and any affected gate; broader crash/soak/benchmark gates are required for storage, recovery, and test-runner units.

**Test scenarios:**
- Public API imports still compile from `src/db.nu`.
- Legacy default and PageV2 explicit selection still behave differently.
- PageV2 production profile rejects unsupported durability/profile/bounds.
- Small committed PageV2 data survives checkpoint/reopen.

**Verification:**
- There is a written map reviewers can compare against.
- Later units have a stable contract test that fails on accidental behavior change.

- [x] **Unit 2: Refactor Configuration, Errors, Manifest, Lock, and Lifecycle**

**Goal:** Make environment lifecycle and production-profile state explicit subsystem responsibilities instead of hidden helpers inside `src/env.nu`.

**Requirements:** R1, R2, R4, R5, R6, R9

**Dependencies:** Unit 1

**Files:**
- Modify: `src/env.nu`
- Modify: `src/config.nu`
- Modify: `src/errors.nu`
- Modify: `src/manifest.nu`
- Modify: `src/env_lock.nu`
- Create: `src/env_registry.nu`
- Create: `src/production_profile.nu`
- Test: `tests/env_basic_test.nu`
- Test: `tests/env_lock_test.nu`
- Test: `tests/manifest_test.nu`
- Test: `tests/manifest_exact_test.nu`
- Test: `tests/page_production_contract_test.nu`
- Test: `tests/page_close_manifest_failure_test.nu`

**Approach:**
- Extract process-local duplicate-open registry into `src/env_registry.nu`.
- Make `src/env_lock.nu` own owner-lock acquire/release and cleanup failure classification.
- Make `src/manifest.nu` own manifest payload generation, exact parsing, dirty/clean markers, mismatch errors, and compatibility checks.
- Move limited-production profile checks and runtime bounds into `src/production_profile.nu`.
- Keep `src/env.nu` responsible for open/close orchestration and public handles, but remove low-level parsing and lock mechanics.
- Preserve close failure semantics: hard close failure keeps ownership; clean-marker-only failure may leave dirty marker and return success only where current behavior already allows it.
- Keep lifecycle extraction order conservative: registry first, then lock, then manifest, then profile checks. That order reduces cleanup risk because failed-open and failed-close paths can be revalidated after each move.

**Test scenarios:**
- Duplicate live opens are rejected and released only after successful close.
- Owner lock behavior remains stable across close failures and retries.
- Contradictory manifests are rejected by exact parsing.
- Dirty manifest is recovered by normal reopen path.
- Production bounds still reject unsupported keys/values/record counts.

**Verification:**
- `src/env.nu` no longer owns manifest parsing or lock-file mechanics.
- Error categories remain stable.

- [x] **Unit 3: Refactor Public API Dispatch and Engine Runtime**

**Goal:** Separate public facade, engine selection, legacy engine calls, PageV2 engine calls, and transaction runtime classification.

**Requirements:** R1, R2, R3, R4, R5, R6, R9

**Dependencies:** Unit 2

**Files:**
- Modify: `src/env.nu`
- Modify: `src/engine.nu`
- Modify: `src/page_engine.nu`
- Create: `src/legacy_engine.nu`
- Create: `src/txn_runtime.nu`
- Modify: `src/db.nu`
- Test: `tests/engine_selection_test.nu`
- Test: `tests/engine_differential_test.nu`
- Test: `tests/page_db_create_sync_failure_test.nu`
- Test: `tests/page_txn_failure_test.nu`
- Test: `tests/page_txn_sync_failure_test.nu`
- Test: `tests/page_txn_apply_failure_test.nu`
- Test: `tests/txn_append_failure_test.nu`

**Approach:**
- Keep `src/env.nu` as the stable public handle facade.
- Move legacy engine-specific database open/put/get/delete/cursor/txn behavior into `src/legacy_engine.nu`.
- Turn `src/page_engine.nu` into the PageV2 public internal boundary for database open, read/write, checkpoint, clean, close, and recovery-required checks.
- Move shared transaction lifecycle and failure classification helpers into `src/txn_runtime.nu`.
- Keep error semantics unchanged: append failure closes transaction; sync ambiguity returns `DbDurabilityAmbiguous`; post-commit apply failure returns `DbRecoveryRequired`; db-create ambiguity blocks mutation until recovery.
- Prefer a thin dispatch table or explicit engine-specific helper calls over a generic abstraction layer. There are only two engines, and over-generalizing the dispatch path would make failure classification harder to audit.

**Test scenarios:**
- Legacy and PageV2 public APIs still pass differential cases where behavior overlaps.
- PageV2 db-create sync ambiguity remains recovery-required.
- Transaction append/sync/apply failures preserve exact error categories.
- Existing cursor and binding API behavior remains unchanged.

**Verification:**
- Engine-specific branches in `src/env.nu` shrink to dispatch calls.
- New engine boundary modules can be reviewed without reading all lifecycle code.

- [x] **Unit 4: Refactor PageV2 Storage Kernel Boundaries**

**Goal:** Split the PageV2 storage kernel into coherent modules around page/tree invariants while preserving exact tree behavior and on-disk format.

**Requirements:** R3, R4, R5, R6, R9

**Dependencies:** Unit 3

**Files:**
- Modify: `src/page_btree.nu`
- Create: `src/page_btree_types.nu`
- Create: `src/page_btree_codec.nu`
- Create: `src/page_btree_read.nu`
- Create: `src/page_btree_mutation.nu`
- Create: `src/page_btree_delete.nu`
- Create: `src/page_btree_verify.nu`
- Create: `src/page_overflow.nu`
- Modify: `src/page_format.nu`
- Modify: `src/page_file.nu`
- Test: `tests/page_btree_multilevel_test.nu`
- Test: `tests/page_btree_cow_update_test.nu`
- Test: `tests/page_btree_cow_insert_delete_test.nu`
- Test: `tests/page_btree_cow_split_test.nu`
- Test: `tests/page_btree_internal_rebalance_test.nu`
- Test: `tests/page_btree_overflow_test.nu`
- Test: `tests/page_btree_space_policy_test.nu`

**Approach:**
- Extract shared PageV2 tree structs/constants and page-kind helpers into `page_btree_types`.
- Extract leaf/internal payload codecs and bounded-size checks into `page_btree_codec`.
- Extract overflow chain allocation/load/free-page collection into `page_overflow`.
- Extract read-only descent/count/snapshot/cursor support into `page_btree_read`.
- Extract COW put/update/insert/split propagation into `page_btree_mutation`.
- Extract delete collapse, sibling merge/redistribution, and root compression into `page_btree_delete`.
- Extract structural, catalog-page, overflow-chain, child-height, and space-policy verification into `page_btree_verify`.
- Keep `src/page_btree.nu` as a facade that preserves existing function names for callers.
- Move codecs and pure helpers before mutation code. Mutation extraction should happen only after the read path and verification path can call the extracted codecs, because those two paths give the fastest signal that page bytes still mean the same thing.

**Test scenarios:**
- Existing tree tests pass without expected-output changes.
- Point reads remain tree-descent, not full snapshot.
- Insert split propagation and delete rebalance preserve ordering and page ownership.
- Overflow values round-trip and verify after checkpoint/reopen.
- Structural and space-policy verifiers still catch known corruptions.

**Verification:**
- `src/page_btree.nu` becomes a facade plus orchestration layer.
- On-disk page bytes remain compatible with pre-refactor tests.

- [ ] **Unit 5: Refactor PageV2 Catalog, Checkpoint, Recovery, and Cleaner Authority**

**Goal:** Make root-map/catalog/page-file/WAL authority explicit and shared across recovery, cleaner, verify, backup, salvage, and stats.

**Requirements:** R3, R4, R5, R6, R8, R9

**Dependencies:** Unit 4

**Files:**
- Modify: `src/page_catalog.nu`
- Modify: `src/page_recovery.nu`
- Modify: `src/page_cleaner.nu`
- Create: `src/page_checkpoint.nu`
- Create: `src/page_replay.nu`
- Create: `src/page_catalog_verify.nu`
- Create: `src/page_inspect.nu`
- Modify: `src/verify.nu`
- Modify: `src/stats.nu`
- Modify: `src/backup.nu`
- Modify: `src/salvage.nu`
- Test: `tests/page_recovery_test.nu`
- Test: `tests/page_checkpoint_preflight_test.nu`
- Test: `tests/page_checkpoint_retention_test.nu`
- Test: `tests/page_cleaner_test.nu`
- Test: `tests/page_multi_database_test.nu`
- Test: `tests/verify_test.nu`
- Test: `tests/backup_restore_test.nu`
- Test: `tests/salvage_test.nu`
- Test: `tests/stats_test.nu`

**Approach:**
- Make `page_checkpoint` own root-map payload encode/decode, checkpoint version handling, publish preflight, and flush/sync sequencing.
- Make `page_replay` own replay from checkpoint/root-map plus WAL deltas.
- Make `page_catalog_verify` own cross-database page ownership checks and catalog-level structural validation.
- Make `page_inspect` provide read-only inspection primitives for verify/stats/backup/salvage/cleaner.
- Keep `page_catalog` focused on live named-database state and allocator/free-list state.
- Ensure cleaner preflight, verify, stats, backup, and salvage use the same inspection/recovery code path instead of subtly parallel logic.
- Treat checkpoint publication as the boundary with the strictest review bar: page flush/sync, root-map append/sync, allocator/free-list publication, and cleaner retention must stay in the same order as today unless a separate correctness plan changes it.

**Test scenarios:**
- Recovery from page-file/root-map plus WAL remains authoritative.
- Cleaner refuses unsafe retirement when verification or recovery preflight fails.
- Backup/restore validates through the same durable inspection path as verify.
- Salvage remains read-only and can fall back without mutating the source home.
- Stats report the same checkpoint/free-list/page ownership facts as verify.

**Verification:**
- There is one documented durable-truth path for manifest + WAL + page file + root map.
- Operational tools no longer duplicate format/recovery assumptions.

- [ ] **Unit 6: Refactor Transaction, Locking, and Concurrency Invariants**

**Goal:** Gather concurrency and transaction invariants into reviewable runtime modules while preserving the current no-wait limited-production model.

**Requirements:** R1, R2, R4, R5, R6, R9

**Dependencies:** Unit 3 and Unit 5

**Files:**
- Modify: `src/txn.nu`
- Modify: `src/lock.nu`
- Modify: `src/page_cache.nu`
- Modify: `src/txn_runtime.nu`
- Modify: `src/page_engine.nu`
- Test: `tests/page_lock_wait_test.nu`
- Test: `tests/page_reader_stability_test.nu`
- Test: `tests/page_txn_isolation_test.nu`
- Test: `tests/page_txn_failure_test.nu`
- Test: `tests/page_txn_sync_failure_test.nu`
- Test: `tests/page_txn_apply_failure_test.nu`
- Test: `tests/lifecycle_test.nu`

**Approach:**
- Make record-lock lifecycle and reader/writer gate ownership explicit in runtime helpers.
- Keep the supported no-wait semantics and current read model: read-your-writes for transaction overlay, latest-visible non-cursor reads, snapshot cursor stability, and conflicts before durable commit boundary.
- Centralize transaction close/cleanup rules after append failure, sync ambiguity, apply failure, abort, and close.
- Ensure recovery-required state blocks mutating APIs through a single guard.
- Avoid expanding isolation semantics during this refactor. Any temptation to add waiting, timeouts, deadlock detection, or repeatable-read promises should be deferred to a separate concurrency plan.

**Test scenarios:**
- Same DB/key write conflicts return deterministic no-wait errors.
- Different key and different DB writes remain independent where currently allowed.
- Snapshot cursors block conflicting PageV2 commits before WAL append.
- Append failure, sync ambiguity, and apply failure still classify exactly.
- Closed transaction handles remain rejected.

**Verification:**
- Concurrency behavior is documented in code-level modules instead of spread across facade logic.
- Unit 4 production-readiness semantics stay intact.

- [ ] **Unit 7: Refactor Test Infrastructure and Release Evidence**

**Goal:** Make the broad test suite easier to extend without reducing logical case coverage or hiding evidence.

**Requirements:** R6, R7, R9

**Dependencies:** Units 1-6 can proceed partially in parallel, but this unit should land after at least one lifecycle/engine extraction and one storage-authority extraction have shaped real helper needs.

**Files:**
- Create: `tests/test_env.nu`
- Create: `tests/test_values.nu`
- Create: `tests/test_assert.nu`
- Create: `tests/test_model.nu`
- Create: `tests/run_common.sh`
- Modify: `tests/page_case_ledger.nu`
- Modify: `tests/page_test_profiles.nu`
- Modify: `tests/run_tests.sh`
- Modify: `tests/run_crash_safety.sh`
- Modify: `tests/run_soak.sh`
- Modify: `tests/run_benchmarks.sh`
- Modify: `tests/run_coverage_matrix.sh`
- Modify one representative PageV2 test family from each category before wider migration: lifecycle/profile, B+tree structure, transaction/fault, operations, and coverage-ledger tests.
- Modify: `docs/test-matrix.md`
- Modify: `docs/test-coverage-50x.md`
- Modify: `docs/release-evidence-template.md`

**Approach:**
- Extract common home cleanup, production config creation, PageV2 open helpers, checkpoint/reopen helpers, and basic model assertions.
- Keep individual tests explicit about the scenario they prove; helpers should remove setup noise, not obscure the case.
- Consolidate runner setup/import-root logic into `run_common.sh`.
- Keep coverage ledger case IDs visible and preserve category floor reporting.
- Refactor one test family from each category first, verify the helper shape, then migrate repeated families in small commits.

**Test scenarios:**
- Fast suite, crash suite, soak suite, benchmark suite, and coverage matrix still run from package root and from an external cwd.
- Coverage release profile still enforces floors and fails below threshold.
- Existing seed/history corpus remains reproducible.
- Refactored tests emit the same or clearer case evidence.

**Verification:**
- Test helpers reduce duplication without reducing case count or release evidence.
- Runner behavior remains stable for local and CI-style invocation.

- [ ] **Unit 8: Align Documentation, Review Workflow, and Completion Gates**

**Goal:** Finish the systemic refactor with docs that match the new architecture and gates that prove no production claim changed.

**Requirements:** R1, R2, R3, R4, R5, R6, R7, R8, R9

**Dependencies:** Units 1-7

**Files:**
- Modify: `README.md`
- Modify: `docs/architecture.md`
- Modify: `docs/production-v2.md`
- Modify: `docs/production-readiness.md`
- Modify: `docs/operations.md`
- Modify: `docs/troubleshooting.md`
- Modify: `docs/release-gates.md`
- Modify: `docs/refactor-architecture-map.md`

**Approach:**
- Update documentation to describe the new subsystem map and ownership boundaries.
- Keep production language honest: PageV2 remains a narrow limited-production candidate, legacy remains default, unsupported features remain unsupported.
- Add a refactor completion checklist with required commands and review expectations.
- Run a final local review focused on accidental behavior change, state-authority duplication, and test helper over-abstraction.

**Required final verification:**
- `tests/run_tests.sh`
- Run the full test runner from an external cwd.
- `tests/run_crash_safety.sh`
- `tests/run_soak.sh`
- `tests/run_benchmarks.sh`
- `NURL_DB_COVERAGE_PROFILE=release tests/run_coverage_matrix.sh`
- `git diff --check`
- A code review pass with no open P1/P2 findings for data integrity, recovery, lifecycle, production profile, or release gates.

**Verification:**
- Documentation and code agree on subsystem ownership.
- Release evidence proves the refactor did not weaken behavior.
- The plan can be marked complete only after final review and all gates pass.

## System-Wide Impact

- `nurl-db` public users should see no source-level API change.
- Internal contributors should get clearer ownership: lifecycle/profile, engine dispatch, PageV2 storage kernel, durable-state authority, operations, and tests.
- Review risk should drop because future changes can land against smaller modules with clearer invariants.
- The package should remain clean-room and not claim Berkeley DB compatibility.
- The NURL language checkout remains a dependency, not a place where database architecture leaks.
- Failure propagation should become easier to audit because each terminal class has one runtime owner rather than being classified ad hoc at call sites.
- Operational tools should become more trustworthy because they share durable inspection/replay logic with recovery instead of reinterpreting storage state independently.
- Test maintenance should become cheaper without weakening evidence because shared helpers own setup mechanics while case ledgers keep scenario coverage visible.

## Risks & Mitigations

- **Risk: behavior changes during movement.** Mitigate with contract tests first and by running affected release gates after each unit.
- **Risk: import cycles or compiler stress from splitting modules.** Mitigate by extracting smaller slices, keeping facade wrappers, and documenting temporary boundaries.
- **Risk: test helpers hide important scenarios.** Mitigate by keeping case IDs and scenario names explicit at call sites.
- **Risk: operational tools drift from recovery truth.** Mitigate by routing verify/stats/backup/salvage/cleaner through shared inspection and replay APIs.
- **Risk: docs overstate maturity after cleanup.** Mitigate by preserving limited-production language and default-engine policy.
- **Risk: transient duplicate ownership during extraction.** Mitigate by treating the durable authority matrix as a hard review checklist; duplicated parser/replay/validation logic should be temporary within one unit only.
- **Risk: facade wrappers become permanent clutter.** Mitigate by naming compatibility wrappers clearly and removing them in the same unit when callers are migrated.
- **Risk: release gates become too expensive for each small move.** Mitigate by requiring fast and affected-area gates per unit, then full crash/soak/benchmark/coverage gates at storage-authority and completion boundaries.

## Success Metrics

- `src/env.nu`, `src/page_btree.nu`, and `src/page_catalog.nu` no longer contain unrelated subsystem responsibilities.
- Manifest/lock/profile lifecycle behavior is owned by named modules with direct tests.
- PageV2 storage-kernel invariants are split into codecs, read paths, mutation, delete/rebalance, overflow, and verification modules.
- Recovery, cleaner, verify, stats, backup, and salvage share durable inspection/replay paths.
- Release gate commands pass after each relevant unit and all final gates pass at completion.
- 50x coverage ledger and category floors remain intact or improve.
- No public API, file-format, production-profile, or default-engine behavior changes.

## Sources & References

- Origin requirements: `docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md`
- Production readiness plan: `docs/plans/2026-05-20-002-feat-pagev2-production-readiness-beta-plan.md`
- 50x coverage plan: `docs/plans/2026-05-21-001-feat-pagev2-50x-test-coverage-beta-plan.md`
- Current package docs: `README.md`, `docs/architecture.md`, `docs/production-v2.md`, `docs/release-gates.md`, `docs/test-coverage-50x.md`
- Berkeley DB synthesis note: `../berkeley-db-research.md`
