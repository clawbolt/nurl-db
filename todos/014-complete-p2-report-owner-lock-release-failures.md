---
status: complete
priority: p2
issue_id: "014"
tags: [code-review, reliability, lifecycle, operations]
dependencies: []
---

# Report Owner Lock Release Failures

## Problem Statement

`env_close` returns success after calling `env_owner_lock_release`, but the release helper ignores failure to remove the production `owner.lock` directory. A close success can therefore leave the environment locked on disk, causing the next production open or backup to fail unexpectedly.

This breaks the close contract that success means ownership has been released.

## Findings

- `src/env_lock.nu:64` through `src/env_lock.nu:70` returns `v` and ignores `dir_remove` errors.
- `src/env.nu:675` calls `env_owner_lock_release`, then `src/env.nu:683` returns success unconditionally after freeing state.
- The fault vocabulary includes lock cleanup concepts, but owner lock release has no observable error path.

## Proposed Solutions

### Option 1: Make Owner Lock Release Fallible

**Approach:** Change `env_owner_lock_release` to return `!v NurlDbErr`, propagate release failure from `env_close`, and keep the environment handle owned when lock release fails.

**Pros:**
- Restores a precise close contract.
- Makes production lock cleanup failures visible.

**Cons:**
- Requires touching every release call in open-failure and close paths.
- Need care to avoid leaking memory on partial close failures.

**Effort:** Medium

**Risk:** Medium

---

### Option 2: Add Best-Effort Cleanup With Explicit Dirty Diagnostic

**Approach:** Keep close success but write diagnostics/stats indicating the lock release failed and provide a recovery helper to remove stale locks safely.

**Pros:**
- Smaller API churn.

**Cons:**
- Still allows close success while ownership was not actually released.
- Less safe for production automation.

**Effort:** Small

**Risk:** Medium

## Recommended Action

To be filled during triage.

## Technical Details

**Affected files:**
- `src/env_lock.nu`
- `src/env.nu`
- `tests/page_close_failure_test.nu`
- `tests/env_lock_test.nu`

**Related components:**
- Production owner lock
- Environment close contract
- Backup close-required checks

## Resources

- Code review finding from 2026-05-21 comprehensive local review.

## Acceptance Criteria

- [x] Owner lock release failure is observable.
- [x] `env_close` success means the owner lock was removed or was not held.
- [x] If close returns an error due to lock cleanup, the caller retains a valid handle and can retry.
- [x] Regression tests cover injected owner-lock cleanup failure.

## Work Log

### 2026-05-21 - Initial Discovery

**By:** Codex

**Actions:**
- Reviewed production owner lock acquire/release and close lifecycle.
- Confirmed release errors are discarded after close state is freed.

**Learnings:**
- The manifest clean-marker fallback is documented, but owner-lock cleanup needs a stricter contract.

### 2026-05-21 - Completed

**By:** Codex

**Actions:**
- Changed `env_owner_lock_release` to return `!v NurlDbErr` and report injected or real lock-directory removal failures.
- Made `env_close` keep enough log state to retry close after owner-lock cleanup failure.
- Added an `env_lock_test` regression for lock cleanup failure, duplicate-open rejection while the handle is still owned, and successful retry.

**Learnings:**
- Close retry needs a separate "closed file, retained state" log path so lifecycle cleanup can fail without making the environment handle unretryable.
