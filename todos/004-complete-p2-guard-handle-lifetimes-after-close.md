---
status: complete
priority: p2
issue_id: "004"
tags: [code-review, reliability, ownership, api]
dependencies: []
---

# Guard Handle Lifetimes After Close

## Problem Statement

`Database`, `Transaction`, and `Cursor` handles store raw pointers to environment-owned state. If a caller closes an `Environment` before freeing dependent handles, later use of those handles dereferences freed memory. The README documents the expected free order, but the public API does not enforce or detect it.

## Findings

- `src/env.nu:556-560` stores `env_ctl` as a raw pointer in `DatabaseState`.
- `src/env.nu:599-607` frees `EnvState`, catalog, stores, locks, and log during `env_close`.
- `src/env.nu:685-688`, `src/env.nu:715-720`, and cursor functions dereference the stored environment pointer afterward.
- README mentions `env_close`, `database_free`, `transaction_free`, and `cursor_free`, but there is no runtime guard or negative test.

## Proposed Solutions

### Option 1: Closed Flag And Erroring APIs

**Approach:** Add a `closed` flag to `EnvState`; make public operations return `DbTxnClosed` or a new `DbEnvClosed` when used after close. Delay freeing `EnvState` until dependent handles are gone.

**Pros:**
- Clear user-facing behavior.
- Good foundation for safer handles.

**Cons:**
- Requires reference counting or explicit child handle tracking.
- More invasive.

**Effort:** Large

**Risk:** Medium

---

### Option 2: Parent-Owned Handles

**Approach:** Track open database/transaction/cursor handles in `EnvState` and reject `env_close` while child handles are live.

**Pros:**
- Keeps memory ownership simple.
- Forces safe lifecycle order.

**Cons:**
- Requires handle registration/unregistration in every constructor/free path.
- Cursor currently lives in `cursor.nu`, so cross-module lifecycle hooks are needed.

**Effort:** Medium

**Risk:** Medium

---

### Option 3: Document As Unsafe For Now Plus Tests

**Approach:** Keep current behavior, but add explicit README warnings and tests that demonstrate required free order.

**Pros:**
- Smallest change.

**Cons:**
- Does not prevent crashes or memory corruption.

**Effort:** Small

**Risk:** High

## Recommended Action

Implemented Option 2. Environment state now tracks live database, transaction, and cursor handles. `env_close` returns `DbHandleOpen` while any child handle is still live, so it cannot free environment-owned state before child handles are released.

## Technical Details

Affected files:
- `src/env.nu:556`
- `src/env.nu:599`
- `src/env.nu:685`
- `src/cursor.nu`
- `README.md`

## Resources

- Review target: local `nurl-db` main branch

## Acceptance Criteria

- [x] Using a database/transaction/cursor after `env_close` is rejected deterministically or made impossible.
- [x] `env_close` cannot free state while child handles can still dereference it.
- [x] Tests cover closing with live database and transaction/cursor handles.
- [x] README lifecycle docs match actual behavior.

## Work Log

### 2026-05-20 - Code Review Discovery

**By:** Codex

**Actions:**
- Mapped public handle ownership and pointer paths.
- Identified raw environment pointer reuse after `env_close`.

**Learnings:**
- Manual free APIs need either enforced lifecycle order or explicit unsafe status.

### 2026-05-20 - Rejected Close With Live Child Handles

**By:** Codex

**Actions:**
- Added `DbHandleOpen` and live child-handle counts to `EnvState`.
- Registered database, transaction, and cursor handles on construction and decremented them on `database_free`, `transaction_free`, and `cursor_free`.
- Updated `env_close` to reject close while child handles remain live.
- Added `tests/lifecycle_test.nu` covering live database, transaction, and cursor handles.
- Documented lifecycle order in `README.md` and `docs/architecture.md`.
- Ran `tests/run_tests.sh`, the same test runner from `/tmp`, examples, and `git diff --check`.

**Learnings:**
- Rejecting close keeps ownership simple and avoids delaying `EnvState` freeing with a larger reference-counted handle model.
