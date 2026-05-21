---
status: complete
priority: p2
issue_id: "011"
tags: [code-review, lifecycle, pagev2, recovery]
dependencies: []
---

# Clarify Recovery-Required Close Contract

## Problem Statement

`env_close` reports `DbRecoveryRequired` after it has already completed the environment release path when `EnvState.recovery_required` is set. That means the caller receives an error-shaped result even though the log has closed, the owner lock has been released, the process-local registry entry has been removed, and the environment handle has been freed.

This is inconsistent with the documented `DbIo` close contract, where an `env_close` error means the handle remains owned by the caller and can be retried. A caller that treats all close errors the same way can retry `env_close` on a freed handle or assume duplicate opens remain blocked when they have actually been admitted for recovery.

## Findings

- `src/env.nu:670` marks `clean_ok = F` and `clean_err = DbRecoveryRequired` when recovery is required.
- `src/env.nu:681` through `src/env.nu:688` still release the owner lock, unregister the home, free catalog/tree/lock state, and free the environment control block.
- `src/env.nu:689` then returns `DbRecoveryRequired` after the release path has completed.
- `tests/page_txn_apply_failure_test.nu:124` expects `env_close` after a post-commit apply fault to return `DbRecoveryRequired`, then immediately reopens the environment successfully.
- `README.md:152` documents that `DbIo` from `env_close` means close did not complete and the handle remains owned, but does not define a separate terminal-close error class for `DbRecoveryRequired`.

## Proposed Solutions

### Option 1: Make Recovery-Required Close Return Success

**Approach:** Treat `recovery_required` like the dirty-manifest fallback: leave the manifest dirty, release ownership, free the handle, and return success from `env_close`. Preserve `DbRecoveryRequired` on subsequent mutating APIs before close.

**Pros:**
- Keeps close result semantics simple: success means the handle is gone; error means the caller still owns it.
- Matches the operational instruction to close and reopen for recovery.
- Avoids a freed-handle retry hazard.

**Cons:**
- Callers lose an explicit close-time reminder that recovery is required unless they already saw the original mutating API error.

**Effort:** Small

**Risk:** Low

---

### Option 2: Retain Handle on Recovery-Required Close

**Approach:** If `recovery_required` is set, return `DbRecoveryRequired` before releasing ownership, so the error contract remains retryable.

**Pros:**
- Keeps `DbRecoveryRequired` visible on close.
- Preserves the "error means still owned" rule.

**Cons:**
- Blocks the documented recovery action unless a separate force-close API is added.
- Leaves callers stuck with a handle that cannot mutate and cannot reopen.

**Effort:** Medium

**Risk:** Medium

---

### Option 3: Add a Distinct Terminal-Close Status

**Approach:** Add an explicit close result or error variant that means "close completed and recovery is required on next open."

**Pros:**
- Most precise API semantics.
- Keeps recovery state observable at the close boundary.

**Cons:**
- Expands public error surface.
- Requires more documentation and compatibility tests.

**Effort:** Medium

**Risk:** Medium

## Recommended Action

Prefer Option 1 unless there is a strong API-compatibility reason to keep `DbRecoveryRequired` as a close result. `DbRecoveryRequired` should remain the mutating-operation signal; `env_close` should either complete successfully after releasing ownership or fail before releasing ownership.

## Technical Details

**Affected files:**
- `src/env.nu:659`
- `tests/page_txn_apply_failure_test.nu:124`
- `tests/page_db_create_sync_failure_test.nu:73`
- `README.md:152`
- `docs/production-v2.md:14`
- `docs/troubleshooting.md:17`

**Related components:**
- Environment lifecycle
- PageV2 recovery-required state
- Production owner lock
- Process-local environment registry

## Resources

- Review target: local branch `docs/nurl-db-systemic-refactor-plan`
- Review context: comprehensive nurl-db code review

## Acceptance Criteria

- [x] `env_close` result semantics are unambiguous: any error return either leaves the handle owned and retryable, or is explicitly documented and tested as terminal.
- [x] Recovery-required close behavior is covered by tests that assert owner-lock and duplicate-open state after close.
- [x] Documentation distinguishes mutating-operation `DbRecoveryRequired` from close/reopen lifecycle behavior.
- [x] Existing recovery-required WAL replay tests still pass.

## Work Log

### 2026-05-21 - Fix Implemented

**By:** Codex

**Actions:**
- Changed `env_close` so a recovery-required environment still releases ownership and returns success once `log_close` succeeds.
- Updated recovery-required tests to assert successful close followed by reopen/recovery.
- Updated README and production/troubleshooting/architecture docs to distinguish mutating-operation `DbRecoveryRequired` from close completion semantics.

**Learnings:**
- The cleanest lifecycle contract is: close errors keep the handle owned; a successful close may still leave the manifest dirty when the next open must recover.

### 2026-05-21 - Code Review Discovery

**By:** Codex

**Actions:**
- Reviewed the refactored lifecycle path from the architecture and safety perspectives.
- Confirmed `env_close` frees the environment and releases ownership before returning `DbRecoveryRequired`.
- Compared this behavior with the existing `DbIo` close contract and recovery-required tests.

**Learnings:**
- The recovery path is conservative for data safety, but the close API currently mixes terminal-close and retryable-error meanings in one `!v NurlDbErr` result shape.

## Notes

- This finding does not imply committed data loss. The risk is caller misuse of the environment lifecycle after a recovery-required close.
