# nurl-db Refactor Architecture Map

This map is the behavior-preserving target for the systemic `nurl-db` refactor. It documents ownership boundaries before code moves so reviewers can tell whether a later extraction clarified an invariant or accidentally created a second source of truth.

## Guardrails

- `src/db.nu` remains the public umbrella import.
- `StorageEngine { Legacy }` remains the default engine.
- `StorageEngine { PageV2 }` remains explicit opt-in.
- `PageV2` limited production still requires `Sync` durability, `EnvConfig.production = T`, owner lock, manifest validation, and runtime profile bounds.
- WAL, page, checkpoint, root-map, and manifest formats do not change as part of this refactor.
- Cleaner, recovery, backup, verify, stats, and salvage behavior must keep using the same durable facts.
- The clean-room Berkeley DB/JE non-compatibility statement remains unchanged.

## Current Pressure Points

| Current area | Problem |
| --- | --- |
| `src/env.nu` | Public facade plus environment open/close orchestration, recovery replay, and public handle lifetime management. |
| `src/page_btree.nu` | Page/value codecs, overflow chains, read paths, mutations, delete rebalance, page collection, and verification are in one storage-kernel module. |
| `src/page_catalog.nu` | Live catalog state and allocator/free-list state remain together; checkpoint, replay, verification, and inspection now have named boundaries. |
| `tests/` | Coverage is broad, but setup, production config, cleanup, model assertions, and ledger wiring repeat across many families. |

Unit 2 progress: process-local registry, owner lock, manifest, and production-profile runtime bounds now live in their named modules. `src/env.nu` still orchestrates lifecycle, but no longer owns those low-level helpers directly.

Unit 3 progress: legacy sorted-tree operations now live behind `src/legacy_engine.nu`, PageV2 public internal operations route through `src/page_engine.nu`, and shared transaction close/cleanup helpers live in `src/txn_runtime.nu`. `src/env.nu` still owns the public facade and recovery-required flag, but engine-specific branches have narrowed to dispatch calls.

Unit 6 progress: `src/txn_runtime.nu` now names active-handle validation, no-wait write-lock acquisition, append-failure close, sync-ambiguous close, post-commit apply-failure close, abort close, and active-lock release. `src/page_cache.nu` exposes snapshot reader and exclusive writer gate entry points, and `src/page_engine.nu` uses the exclusive writer names for PageV2 commits.

Unit 4 progress: PageV2 B+tree types, leaf/internal payload codecs, overflow payload primitives, read-path child selection, and duplicate-page-id detection now live in dedicated modules. `src/page_btree.nu` remains the COW orchestration facade for the mutually recursive mutation/delete algorithms.

Unit 5 progress: PageV2 checkpoint compatibility, WAL replay, catalog verification, and read-only durable inspection now have named modules. Cleaner, verify, stats, backup, and salvage consume the same inspection/replay path instead of duplicating page-file and root-map assumptions.

Unit 7 progress: Test runner setup now lives in `tests/run_common.sh`, while common NURL setup helpers live in `tests/test_env.nu`, `tests/test_values.nu`, `tests/test_model.nu`, and `tests/test_assert.nu`. The helper boundary removes repeated boilerplate while leaving case ids, coverage categories, seed/history tuples, and expected terminal classes visible in scenario tests.

## Target Subsystems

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
    Lifecycle --> Profile["production_profile"]

    Dispatch --> Legacy["legacy_engine"]
    Dispatch --> Page["page_engine"]

    Page --> Kernel["PageV2 storage kernel"]
    Page --> Catalog["catalog / root map"]
    Page --> Recovery["checkpoint / recovery / cleaner"]

    Kernel --> Types["btree types"]
    Kernel --> Codec["btree codecs"]
    Kernel --> Reads["read paths"]
    Kernel --> Mutations["COW mutations"]
    Kernel --> Delete["delete / rebalance"]
    Kernel --> Overflow["overflow"]
    Kernel --> Verify["verification"]

    Ops --> Inspect["shared durable inspection"]
```

## Durable Authority Matrix

| Fact or invariant | Intended owner | Required consumers |
| --- | --- | --- |
| Process-local open registry | `src/env_registry.nu` | `env_open`, `env_close`, lifecycle tests |
| Owner lock acquire/release state | `src/env_lock.nu` | lifecycle, production open/close, stats |
| Manifest payload, exact parse, dirty/clean marker | `src/manifest.nu` | open, close, verify, backup, restore, stats |
| Production profile and runtime bounds | `src/production_profile.nu` | env open, database write/delete paths, docs/tests |
| Engine selection and recovery-required guard | `src/engine.nu`, `src/page_engine.nu` | public API facade, transaction runtime, operations |
| Transaction close/cleanup/failure classes | `src/txn_runtime.nu` | legacy engine, PageV2 engine, lock tests |
| Page bytes and tree payload codecs | `src/page_btree_codec.nu` | PageV2 read/mutation/recovery/verify |
| Overflow page chains | `src/page_overflow.nu` | PageV2 mutation, recovery, verify, free-page collection |
| Root-map checkpoint payload | `src/page_checkpoint.nu` | checkpoint, recovery, cleaner, verify, backup |
| Root-map plus WAL replay | `src/page_replay.nu` | env reopen, verify, cleaner preflight, salvage |
| Cross-database page ownership | `src/page_catalog_verify.nu` | recovery, checkpoint preflight, verify, cleaner |
| Read-only durable inspection | `src/page_inspect.nu` | verify, stats, backup, salvage, cleaner |

## PageV2 Durable Inspection Path

`src/page_checkpoint.nu`, `src/page_replay.nu`, `src/page_catalog_verify.nu`, and `src/page_inspect.nu` are the Unit 5 authority boundary. `page_catalog.nu` keeps the live catalog and allocator state, while cleaner, verify, stats, backup, and salvage use shared inspection/replay helpers so they do not each grow their own page-file/WAL assumptions. Compatibility wrappers remain around the original checkpoint and recovery functions to avoid format churn during this behavior-preserving refactor.

## Transaction And Concurrency Boundary

`src/txn_runtime.nu` is the Unit 6 close/cleanup authority for transaction handles. `env.nu` still coordinates the public commit flow, but it delegates active checks, write-lock acquisition, append-failure close, sync-ambiguous close, apply-failure close, abort close, and active-lock release to runtime helpers. `src/page_cache.nu` names reader snapshot and exclusive writer gate entry points, and `src/page_engine.nu` uses those names when a PageV2 commit must conflict with live cursors before WAL append.

The matrix is a review checklist. If an implementation unit duplicates parser, replay, profile, or verification logic for one of these facts, either move that logic into the intended owner or update the plan before proceeding.

## Refactor Phases

| Phase | Units | Purpose |
| --- | --- | --- |
| Guard and lifecycle | 1-3 | Add characterization coverage, then move lifecycle/profile/engine dispatch out of the facade. |
| Storage authority | 4-6 | Split PageV2 storage, catalog/replay, and transaction invariants. |
| Evidence and docs | 7-8 | Consolidate test helpers and align documentation/release gates with the new subsystem map. |

## Required Gate Posture

Every unit must pass the fast deterministic suite. Units that touch storage authority, recovery, cleaner, test runners, or release evidence must also run the affected crash, soak, benchmark, or coverage gates named in the plan.

## Completion Checklist

- Public API and `src/db.nu` umbrella import remain stable.
- Legacy remains the default engine; `PageV2` remains explicit opt-in.
- WAL, page, checkpoint, root-map, and manifest formats remain unchanged.
- PageV2 limited-production bounds, owner lock, manifest validation, and release gates remain intact.
- Fast suite passes from the package root and an external cwd.
- Crash, soak, benchmark, release coverage, and `git diff --check` gates pass serially.
- Final review has no open P1/P2 findings for durable state ownership, recovery, cleaner, lifecycle, production profile, or release evidence.
