---
status: complete
priority: p2
issue_id: "003"
tags: [code-review, reliability, transactions, locking]
dependencies: []
---

# Release Locks On Transaction Write Append Failure

## Problem Statement

`transaction_put` and `transaction_delete` acquire a record lock before appending the log record. If the append fails, the functions return the error without releasing the newly acquired lock or clearly marking the transaction state. Explicit transaction callers can be left with a live transaction that blocks checkpoints, cleaners, and other writers until they know to abort/free it.

## Findings

- `src/env.nu:721-729` acquires a lock and returns append failure directly in `transaction_put`.
- `src/env.nu:745-753` has the same pattern in `transaction_delete`.
- Autocommit wrappers call `transaction_abort` after a write failure, but explicit transaction users receive only the original failure.
- `env_checkpoint` and `env_clean` reject while any lock is held, so this can stall maintenance after an I/O failure.

## Proposed Solutions

### Option 1: Release Lock If Append Fails Before Write Set Mutation

**Approach:** On append failure, release the specific lock acquired for that key if no write was recorded.

**Pros:**
- Minimal behavioral change.
- Keeps transaction active for caller decisions.

**Cons:**
- Needs a `lock_release_key` helper or equivalent.
- Must be careful not to release an older lock already held by the same transaction for prior writes.

**Effort:** Medium

**Risk:** Medium

---

### Option 2: Abort Transaction On Append Failure

**Approach:** Treat append failure as fatal to the transaction: release all locks, clear writes, set inactive, and return the original error.

**Pros:**
- Simpler and conservative after storage failure.
- Avoids ambiguous transaction state.

**Cons:**
- Caller loses ability to retry within the same transaction.
- Needs documentation that storage errors close the transaction.

**Effort:** Small

**Risk:** Low

## Recommended Action

Implemented Option 2. Storage append failure during `transaction_put` or `transaction_delete` now closes the transaction, releases all locks held by that transaction, clears its private write set, and returns the original storage error.

## Technical Details

Affected files:
- `src/env.nu:715`
- `src/env.nu:739`
- `src/lock.nu`
- `tests/txn_test.nu`

## Resources

- Review target: local `nurl-db` main branch

## Acceptance Criteria

- [x] A simulated append failure cannot leave `lock_count` nonzero for a failed write.
- [x] Checkpoint/cleaner behavior after a failed transaction write is deterministic.
- [x] Explicit transaction docs describe whether storage errors keep or close the transaction.
- [x] Package test runner passes.

## Work Log

### 2026-05-20 - Code Review Discovery

**By:** Codex

**Actions:**
- Traced transaction write error paths.
- Compared explicit transaction behavior with autocommit wrappers.

**Learnings:**
- Locks are acquired before log append and only released by later abort/commit/free paths.

### 2026-05-20 - Closed Transactions On Append Failure

**By:** Codex

**Actions:**
- Added `__txn_close_after_storage_failure` in `src/env.nu`.
- Updated `transaction_put` and `transaction_delete` to release locks, reset writes, and mark the transaction inactive when append fails.
- Added `tests/txn_append_failure_test.nu` to simulate a failed log append and assert no lock remains.
- Documented the fatal transaction semantics for storage append failure in `README.md` and `docs/architecture.md`.
- Ran `tests/run_tests.sh`, the same test runner from `/tmp`, examples, and `git diff --check`.

**Learnings:**
- Treating append failure as fatal is simpler and safer than trying to distinguish newly acquired locks from locks held by earlier successful writes in the same transaction.
