---
status: complete
priority: p1
issue_id: "001"
tags: [code-review, data-integrity, recovery, architecture]
dependencies: []
---

# Prevent Duplicate Environment Opens

## Problem Statement

`env_open` allows multiple live `Environment` handles for the same home directory. Each handle opens its own `LogManager`, scans the same existing files, and assigns `next_lsn` independently. If two handles write concurrently or interleave writes, they can emit duplicate LSNs and append based on stale offsets, corrupting recovery history.

## Findings

- `src/env.nu:565` opens a new environment without checking for another live handle for the same home.
- `src/log.nu:420-449` scans the current log and initializes `next_lsn`; a second opener sees the same `max_lsn` as the first.
- `src/log.nu:503-523` increments `next_lsn` only in that handle's local `LogState`.
- README documents that multi-process environment locking is omitted, but same-process duplicate opens are also unsafe and currently not rejected.

## Proposed Solutions

### Option 1: In-Process Open Registry

**Approach:** Add a package-level registry keyed by normalized home path. `env_open` rejects a second live open with a new `DbEnvironmentOpen` or existing error variant, and `env_close` unregisters the path.

**Pros:**
- Smallest implementation.
- Prevents the common same-process corruption path.
- Easy to test deterministically.

**Cons:**
- Does not protect against other processes.
- Needs careful cleanup on `env_open` partial failure.

**Effort:** Small

**Risk:** Low

---

### Option 2: Lock File

**Approach:** Add a durable/open lock file in the environment directory and hold it while the environment is open.

**Pros:**
- Covers same-process and multi-process opens.
- Aligns better with database expectations.

**Cons:**
- Requires new runtime/std support for portable advisory locks or atomic create semantics.
- Needs stale lock handling policy.

**Effort:** Medium

**Risk:** Medium

## Recommended Action

Implemented Option 1. `env_open` now uses a process-local home registry to reject duplicate live opens with `DbEnvOpen`, unregisters after successful `env_close`, and cleans up the registry on partial open failures.

## Technical Details

Affected files:
- `src/env.nu:565` - `env_open`
- `src/log.nu:420` - log scan/open initialization
- `src/log.nu:503` - local LSN allocation
- `README.md` - document single-open guarantee and remaining multi-process limitation

## Resources

- Review target: local `nurl-db` main branch
- Related tests: `tests/env_basic_test.nu`, `tests/log_test.nu`

## Acceptance Criteria

- [x] Opening the same home twice before closing the first environment returns a deterministic error.
- [x] Closing the first environment releases the registry/lock so a later open succeeds.
- [x] Failed `env_open` attempts do not leave the home marked as open.
- [x] README documents the guarantee precisely.
- [x] Package test runner passes.

## Work Log

### 2026-05-20 - Code Review Discovery

**By:** Codex

**Actions:**
- Reviewed `env_open`, `log_open`, and `log_append_record`.
- Identified that LSN allocation is per-handle with no environment ownership guard.

**Learnings:**
- Current tests only cover sequential reopen, not concurrent duplicate opens.

### 2026-05-20 - Implemented Process-Local Open Guard

**By:** Codex

**Actions:**
- Added `DbEnvOpen` and a process-local registry in `src/env.nu`.
- Updated `tests/env_basic_test.nu` to fail if duplicate live opens succeed and to verify later reopen still works after close.
- Documented the same-process guarantee and remaining multi-process limitation in `README.md` and `docs/architecture.md`.
- Ran `tests/run_tests.sh`, the same test runner from `/tmp`, examples, and `git diff --check`.

**Learnings:**
- The guard must register before `log_open` to prevent a second handle from scanning the same log state.
- The registry cleanup path has to run on `log_open` or replay failure so a failed open does not poison later attempts.
