---
status: complete
priority: p2
issue_id: "008"
tags: [code-review, lifecycle, durability, pagev2]
dependencies: []
---

# Preserve Close Contract on Clean-Marker Failure

## Problem Statement

`env_close` returns an error if writing the production manifest clean marker fails, but it has already released the owner lock, unregistered the environment, freed the config/catalog/locks, and freed the environment state. That makes the API contract ambiguous: callers receive a close failure, but the handle is no longer retryable and the environment can be reopened by another owner.

For a production profile, close failure semantics should be crisp. Either close succeeds and the handle is invalid, or close fails and the handle remains valid enough to retry or explicitly abandon.

## Findings

- `src/env.nu:1067` attempts `manifest_write_state(..., "clean")` during production close.
- `src/env.nu:1070` records `clean_ok = F` on clean marker failure.
- `src/env.nu:1073` through `src/env.nu:1080` still release the owner lock, unregister the home, free the catalog, free the lock table, and free the environment state.
- `src/env.nu:1081` then returns the recorded error after the handle has been invalidated.
- Existing close-failure tests cover lower-level close failure retaining the handle, but not manifest clean-marker failure after log close succeeds.

## Proposed Solutions

### Option 1: Treat Clean-Marker Failure as Successful Close With Dirty State

**Approach:** If log close succeeds but writing `state=clean` fails, leave `state=dirty`, release resources, and return success or a distinct warning-like status if the API grows one.

**Pros:**
- Dirty manifest is recoverable by design.
- Keeps close ownership lifecycle simple.

**Cons:**
- Current result type has no warning channel.
- Returning success hides operational signal unless stats/logging are added.

**Effort:** Small

**Risk:** Medium

---

### Option 2: Attempt Clean Marker Before Irreversible Log Close/Free

**Approach:** Reorder close so the clean marker is written before irreversible state teardown, and if it fails, keep the handle/lock/registry intact for retry.

**Pros:**
- Preserves conventional “failed close can be retried” semantics.
- Matches the earlier lifecycle hardening direction.

**Cons:**
- Must ensure clean marker is not written before all required durable state is actually closed/synced.
- More careful ordering required.

**Effort:** Medium

**Risk:** Medium

---

### Option 3: Add Explicit `env_abandon_after_close_error`

**Approach:** Keep failed close handles alive and add an explicit abandon/free path for unrecoverable close failures.

**Pros:**
- Most explicit lifecycle model.

**Cons:**
- API expansion for a narrow failure mode.
- More burden on callers.

**Effort:** Large

**Risk:** Medium

## Recommended Action

Use Option 1. Treat production clean-marker write failure as a successful dirty close: leave `MANIFEST` in `state=dirty`, release ownership normally, and rely on the documented dirty-reopen recovery path. Preserve retryable-handle semantics for lower-level close failures that happen before ownership can be released.

## Technical Details

**Affected files:**
- `src/env.nu:1051` - `env_close`
- `tests/page_close_failure_test.nu` - add manifest clean-marker failure coverage

**Related components:**
- Production manifest state
- Owner lock lifecycle
- Environment registry

## Resources

- Review target: local branch `feat/pagev2-production-readiness`
- Related previous lifecycle todo: `todos/004-complete-p2-guard-handle-lifetimes-after-close.md`

## Acceptance Criteria

- [x] Fault injection covers manifest clean-marker failure during `env_close`.
- [x] A failed close either keeps the environment retryable or returns success after a documented dirty-close fallback.
- [x] No path returns an error after freeing the environment handle unless the API explicitly documents that behavior.
- [x] Owner lock and registry behavior match the selected close contract.
- [x] `tests/run_tests.sh` passes.

## Work Log

### 2026-05-21 - Fix Implemented

**By:** Codex

**Actions:**
- Changed `env_close` so production manifest clean-marker failure is ignored as a dirty-close fallback after log close succeeds.
- Added `tests/page_close_manifest_failure_test.nu` to cover `fault_manifest_write` during close, owner-lock release, dirty manifest retention, and recovery on reopen.
- Documented the dirty-close fallback in README, architecture, and production-readiness notes.
- Ran `tests/run_tests.sh`.

**Learnings:**
- Dirty manifest state is the right recovery signal for this narrow failure because the API currently has no warning channel.

### 2026-05-21 - Code Review Discovery

**By:** Codex

**Actions:**
- Reviewed close lifecycle after production manifest additions.
- Found a post-clean-marker failure path that frees state before returning error.

**Learnings:**
- Lifecycle tests should cover every fault point inside `env_close`, not only the lower-level file close fault.

## Notes

- Dirty manifest recovery is acceptable; ambiguous handle ownership after an error is the problem.
