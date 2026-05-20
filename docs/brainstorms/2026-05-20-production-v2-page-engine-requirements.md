---
date: 2026-05-20
topic: production-v2-page-engine
---

# Production V2 Page Engine

## Problem Frame

`nurl-db` currently proves the shape of a Berkeley DB Java Edition-inspired embedded key/value store: environments, named databases, byte keys, ordered cursors, WAL records, transactions, checkpoints, recovery, and conservative cleaning.

The next step is to move from a working experiment toward a production-grade embedded database foundation. The goal is not Oracle Berkeley DB compatibility. Berkeley DB and Berkeley DB Java Edition are reference models for storage correctness, transaction discipline, recovery boundaries, and operational expectations.

The first production milestone should be narrow and hard: a single-process embedded ordered key/value database whose durable commits survive crashes, whose uncommitted writes do not appear after recovery, and whose B+tree remains structurally valid after injected failures.

## Requirements

- R1. The production target is a single-process embedded database environment. One process owns an environment at a time; cross-process coordination and HA are outside the first milestone.
- R2. The primary workload is a general ordered key/value store: point lookups, inserts, updates, deletes, ordered cursor scans, and transactional updates over byte keys and byte values.
- R3. The default commit policy must be strongly durable. A default `commit` returns only after the WAL commit boundary is forced according to the platform durability primitive.
- R4. Weaker durability modes may exist, but they must be explicit opt-ins and must clearly narrow crash-recovery promises.
- R5. Transaction isolation should be phased. The first production milestone should support a single writer with multiple readers and stable read behavior, while preserving internal/API room for stronger serializable behavior later.
- R6. The v2 engine should use a phased hybrid storage design: a real page-cache-backed B+tree for ordered data, append-only WAL for recovery, checkpoint/recovery boundaries, and dirty page flush. It should not jump directly to the full Berkeley DB JE no-overwrite cleaner model.
- R7. The first B+tree milestone must implement fixed-size pages, leaf pages, internal pages, page split, root split, ordered cursor traversal, dirty page tracking, and page flush/recovery integration.
- R8. Crash-safety is the first release gate. After a crash or injected failure, durable commits must recover, uncommitted transactions must not become visible, and ordered scans must remain valid.
- R9. Fault validation must combine deterministic fault injection with randomized kill/reopen testing. Deterministic injection is the primary coverage mechanism; kill/reopen tests are the long-run confidence layer.
- R10. The v2 page engine should be built alongside the current engine rather than replacing it immediately.
- R11. The v2 engine should be reachable through the same public API semantics behind an explicit experimental selection mechanism, so behavior can be compared against the current engine before v2 becomes the default.
- R12. Berkeley DB concepts may guide terminology and correctness criteria, but the implementation must remain clean-room, with package-owned APIs, tests, and on-disk format.

## Success Criteria

- A test suite can run the same logical ordered-KV scenarios against the current engine and the experimental v2 engine.
- Fault-injection tests cover WAL append, commit sync, page flush, checkpoint, tail truncation, corrupt records, and recovery reopen boundaries.
- Random kill/reopen testing can run repeated transactional workloads without losing durable commits, exposing uncommitted writes, or corrupting ordered traversal.
- Documentation states exactly which production guarantees v2 makes and which Berkeley DB/JE capabilities remain out of scope.
- The current engine remains usable while v2 is developed, so v2 correctness can be built incrementally without breaking the existing package.

## Scope Boundaries

- No Berkeley DB Java Edition API compatibility.
- No Berkeley DB or JE file-format compatibility.
- No Oracle source, tests, or derived implementation details.
- No HA, replication, elections, network restore, or multi-node recovery in the first production milestone.
- No cross-process environment locking in the first production milestone beyond clear rejection or documentation.
- No full serializable concurrency claim in the first production milestone.
- No MVCC snapshot engine in the first production milestone.
- No delete merge/rebalance, page freelist, overflow pages, large-value storage, BIN-delta, or full JE-style cleaner in the first B+tree milestone.
- No performance claim until crash-safety and recovery correctness have their own repeatable verification harness.

## Key Decisions

- Single-process first: This matches the safest embedded shape for the current project and avoids cross-process locking before local crash recovery is solid.
- General ordered KV workload: This keeps the effort aligned with Berkeley DB's strongest access-method lineage and with `nurl-db`'s existing cursor API.
- Strong durability by default: A production database should not surprise users by treating a successful default commit as crash-lossy.
- Phased isolation: Single-writer/multi-reader with stable reads is a credible first production target; full serializable behavior can be planned after the page/recovery foundation is reliable.
- Hybrid v2 storage: A page-cache-backed B+tree plus WAL is the most practical path from the current implementation toward production safety.
- Crash-safety first: Correct recovery is the gate before API expansion, performance tuning, or JE-like cleaner sophistication.
- Parallel v2 engine: Keeping the current engine alive allows differential behavior tests and lowers migration risk.
- Experimental public selection: v2 should be usable through the same semantics without becoming the default too early.

## Dependencies / Assumptions

- NURL runtime durable file primitives are available and can express append, positional read/write, truncate, sync, and close behavior clearly enough for crash-safety tests.
- The current `nurl-db` public API is close enough to preserve while swapping the underlying storage engine through an explicit experimental selection mechanism.
- Fault injection can be added at the storage boundary without requiring production users to depend on test-only behavior.
- The project can keep a clean-room boundary by using Berkeley DB documentation as conceptual reference only.

## Outstanding Questions

### Resolve Before Planning

None.

### Deferred to Planning

- [Affects R3][Technical] Define the exact durability policy names and which file/directory sync operations each policy performs.
- [Affects R5][Technical] Define the first stable-read mechanism for multi-reader behavior without overcommitting to MVCC.
- [Affects R6][Technical] Choose page identity, root tracking, checkpoint metadata, and recovery ordering invariants.
- [Affects R9][Technical] Choose the fault-injection interface and the first deterministic failure matrix.
- [Affects R11][Technical] Choose the experimental engine selection surface and migration path to a future default.

## Next Steps

-> /prompts:ce-plan for structured implementation planning.
