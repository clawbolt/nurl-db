---
status: pending
priority: p3
issue_id: "005"
tags: [code-review, simplicity, performance, recovery]
dependencies: []
---

# Simplify Replay And Maintenance Scans

## Problem Statement

Recovery, cleaner utilization, and checkpoint-file lookup repeatedly rescan and decode log files. The current approach is acceptable for the prototype, but the logic is duplicated and gets expensive as logs grow. It also makes correctness review harder because checkpoint location, recovery inspection, and file utilization are computed in separate passes.

## Findings

- `src/recovery.nu:48-101` scans all records, then calls `log_record_file_for_lsn`.
- `src/log.nu:373-403` rescans files to locate an LSN.
- `src/cleaner.nu:48-97` calls recovery inspection, then log file listing and file size checks.
- `src/cleaner.nu:99-118` repeats utilization scanning just to sum obsolete bytes.
- `src/env.nu:363-551` contains a large replay function with several responsibilities mixed together.

## Proposed Solutions

### Option 1: Add Scan Metadata

**Approach:** Extend `LogScanResult` to include per-record file id and encoded length, or add a parallel `ScannedRecord` metadata type.

**Pros:**
- Eliminates extra file scans for checkpoint location and utilization.
- Makes cleaner decisions traceable to one scan.

**Cons:**
- Changes several APIs and tests.

**Effort:** Medium

**Risk:** Low

---

### Option 2: Split Replay Into Smaller Helpers First

**Approach:** Break `__catalog_replay` into checkpoint selection, checkpoint load, record replay, and transaction replay helpers before optimizing scans.

**Pros:**
- Improves readability without changing behavior.
- Lower risk starting point.

**Cons:**
- Does not immediately improve asymptotic performance.

**Effort:** Small

**Risk:** Low

## Recommended Action

To be filled during triage.

## Technical Details

Affected files:
- `src/env.nu:363`
- `src/log.nu:373`
- `src/recovery.nu:48`
- `src/cleaner.nu:48`

## Resources

- Review target: local `nurl-db` main branch

## Acceptance Criteria

- [ ] Checkpoint location is available without rereading every log file.
- [ ] Cleaner obsolete-byte calculation does not rescan the same records repeatedly.
- [ ] Replay logic is split into smaller helpers with equivalent tests.
- [ ] Package test runner passes.

## Work Log

### 2026-05-20 - Code Review Discovery

**By:** Codex

**Actions:**
- Reviewed recovery and cleaner scan call graph.
- Identified repeated full-log passes and large replay function complexity.

**Learnings:**
- A small scan metadata type would serve both performance and reviewability.
