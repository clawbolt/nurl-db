---
status: complete
priority: p2
issue_id: "015"
tags: [code-review, reliability, wal, resource-exhaustion]
dependencies: []
---

# Keep Log Manager Valid After Rotation Failure

## Problem Statement

Log rotation closes the current file, advances `current_file` and `current_offset`, then opens the next file. If opening the next file fails, `__log_rotate_if_needed` returns an error after mutating `LogState` and after closing the old file. The live environment can continue holding a `LogManager` whose file handle and file id no longer describe a usable append target.

This turns a transient rotation failure into a poisoned live environment without marking it recovery-required.

## Findings

- `src/log.nu:523` through `src/log.nu:526` syncs and closes the current file before opening the next one.
- `src/log.nu:527` through `src/log.nu:532` advances `current_file/current_offset` before `__open_file` succeeds.
- Callers such as `transaction_put` and `transaction_commit` treat the append failure as a transaction failure and leave the environment usable, but the underlying log manager may now point at a closed file.

## Proposed Solutions

### Option 1: Open the Next File Before Committing Rotation State

**Approach:** Compute the next file id, open the new file first, then sync/close the old file and update `LogState` only after all steps needed for a usable append target have succeeded.

**Pros:**
- Keeps `LogManager` internally valid after a failed rotation attempt.
- Localizes the fix to WAL rotation.

**Cons:**
- Requires careful ordering so old and new handles are not leaked.

**Effort:** Medium

**Risk:** Medium

---

### Option 2: Mark the Environment Recovery-Required After Rotation Failure

**Approach:** Keep the current rotation ordering but classify rotation failure as environment-fatal, closing the transaction and forcing close/reopen.

**Pros:**
- Clear failure semantics for callers.

**Cons:**
- More plumbing from log errors into env state.
- Still leaves close behavior around the closed file to handle carefully.

**Effort:** Medium

**Risk:** Medium

## Recommended Action

To be filled during triage.

## Technical Details

**Affected files:**
- `src/log.nu`
- `src/env.nu`
- WAL rotation tests or fault-injection matrix tests

**Related components:**
- WAL append
- Transaction append failure cleanup
- Recovery-required lifecycle

## Resources

- Code review finding from 2026-05-21 comprehensive local review.

## Acceptance Criteria

- [x] A failed rotation leaves `LogManager` able to retry appends or marks the environment recovery-required.
- [x] `current_file`, `current_offset`, and the open file handle are updated atomically from the caller's perspective.
- [x] Tests inject next-log-file open failure or equivalent rotation failure.
- [x] Subsequent close behavior after rotation failure is deterministic and documented.

## Work Log

### 2026-05-21 - Initial Discovery

**By:** Codex

**Actions:**
- Traced `log_append_record` through `__log_rotate_if_needed`.
- Found that rotation mutates state and closes the old file before the new append target is guaranteed.

**Learnings:**
- Transaction-level append cleanup is not enough if the shared log manager becomes internally invalid.

### 2026-05-21 - Completed

**By:** Codex

**Actions:**
- Reordered WAL rotation so the next log file opens before old-file close, and `LogState` is updated only after the new append target is usable.
- Added a rotation close-fault regression that verifies failed rotation does not advance `current_file` or `next_lsn`, and the next append can retry successfully.
- Kept deterministic close behavior intact through the existing close and WAL suites.

**Learnings:**
- Rotation must treat file-id, offset, and file handle replacement as one publish step; transaction cleanup cannot repair a poisoned shared log manager.
