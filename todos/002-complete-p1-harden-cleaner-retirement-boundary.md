---
status: complete
priority: p1
issue_id: "002"
tags: [code-review, data-integrity, cleaner, recovery]
dependencies: []
---

# Harden Cleaner Retirement Boundary

## Problem Statement

`cleaner_retire_before_checkpoint` trusts caller-provided `checkpoint_file` and deletes every lower-numbered log file. Because this helper is exported through `src/db.nu`, a caller can pass a file id greater than the actual checkpoint file and delete the only durable checkpoint snapshot plus older records.

## Findings

- `src/cleaner.nu:121` exposes `cleaner_retire_before_checkpoint home checkpoint_file checkpoint_lsn`.
- `src/cleaner.nu:129-131` validates that a checkpoint with at least the requested LSN exists, but does not prove that `checkpoint_file` is the file containing `checkpoint_lsn`.
- `src/cleaner.nu:158-166` deletes all files with `file_id < checkpoint_file`.
- `src/env.nu:638-645` uses the helper safely by passing `log_current_file`, but public callers can bypass that safe path.

## Proposed Solutions

### Option 1: Derive Checkpoint File Internally

**Approach:** Change the retirement function to accept only `home` and `checkpoint_lsn`, then call `log_record_file_for_lsn` internally and delete only files before that verified file.

**Pros:**
- Removes the unsafe caller-controlled deletion boundary.
- Keeps explicit maintenance helper available for tests.
- Simple deterministic test coverage.

**Cons:**
- Requires updating tests and `env_clean`.

**Effort:** Small

**Risk:** Low

---

### Option 2: Make Direct Retirement Non-Public

**Approach:** Stop importing `cleaner.nu` from `src/db.nu`; expose only `env_clean` and `cleaner_file_utilization_home`.

**Pros:**
- Reduces public API surface.
- Encourages the safe checkpoint-then-retire workflow.

**Cons:**
- NURL modules do not currently enforce true privacy if users import internals directly.
- Tests still need an internal import path.

**Effort:** Small

**Risk:** Low

## Recommended Action

Implemented Option 1 and narrowed the unsafe surface. Public cleaner retirement now accepts only `home` and `checkpoint_lsn`, verifies that the LSN is the latest recovered checkpoint, derives the checkpoint file with `log_record_file_for_lsn`, and delegates deletion to a file-private helper.

## Technical Details

Affected files:
- `src/cleaner.nu:121`
- `src/cleaner.nu:158`
- `src/env.nu:638`
- `src/db.nu`
- `tests/cleaner_test.nu`

## Resources

- Review target: local `nurl-db` main branch

## Acceptance Criteria

- [x] Direct cleaner retirement derives the checkpoint file from the checkpoint LSN.
- [x] Passing a mismatched/high file id is impossible or rejected.
- [x] A regression test proves the public cleaner path no longer accepts a caller-supplied file boundary.
- [x] `env_clean` still reduces file count after checkpoint and preserves reopen data.
- [x] Package test runner passes.

## Work Log

### 2026-05-20 - Code Review Discovery

**By:** Codex

**Actions:**
- Reviewed cleaner deletion logic and public umbrella imports.
- Found that the safe `env_clean` path wraps an unsafe public helper.

**Learnings:**
- Cleaner file deletion should trust recovered log facts, not caller-supplied file ids.

### 2026-05-20 - Derived Cleaner Boundary From Checkpoint LSN

**By:** Codex

**Actions:**
- Replaced the public caller-supplied retirement boundary with `cleaner_retire_before_checkpoint_lsn`.
- Made the file-id retirement helper private under NURL strict visibility and kept `cleaner_file_utilization_home` public.
- Updated `env_clean`, `tests/cleaner_test.nu`, `README.md`, and `docs/architecture.md`.
- Ran `tests/run_tests.sh`, the same test runner from `/tmp`, examples, and `git diff --check`.

**Learnings:**
- NURL's arity diagnostics are not reliable enough to use as the only safety signal here, so the safe public API uses a new name and strict file visibility.
