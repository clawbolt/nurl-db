---
status: complete
priority: p2
issue_id: "012"
tags: [code-review, reliability, recovery, legacy-engine]
dependencies: []
---

# Classify Legacy Db-Create Sync Ambiguity

## Problem Statement

The legacy engine path for `env_open_database` returns `DbDurabilityAmbiguous` directly when the `db-create` record was appended but the sync failed. Unlike the PageV2 path, it does not mark the environment recovery-required. The live process can keep using the environment with `next_db_id` unchanged even though a durable catalog mutation may already exist in WAL.

This makes retry behavior ambiguous and can produce duplicate or contradictory catalog facts before the required close/reopen boundary.

## Findings

- `src/page_engine.nu:56` special-cases `DbDurabilityAmbiguous` from `log_append_record` and returns `DbRecoveryRequired`.
- `src/env.nu:761` through `src/env.nu:765` returns the legacy append error directly for the same `db-create` operation.
- `src/log.nu:573` through `src/log.nu:579` shows `Sync` append can return `DbDurabilityAmbiguous` after the record was appended and `next_lsn` advanced.
- Legacy replay adds database records by name and does not reject duplicate ids, so a caller that retries a different name after an ambiguous create can make recovery load multiple names for the same id.

## Proposed Solutions

### Option 1: Mirror PageV2 Recovery-Required Handling

**Approach:** In the legacy `env_open_database` path, convert `DbDurabilityAmbiguous` from `db-create` append into `DbRecoveryRequired`, set `st.recovery_required`, and require close/reopen before more catalog work.

**Pros:**
- Matches the PageV2 structural mutation contract.
- Small, targeted change.
- Prevents live retries from creating contradictory catalog records.

**Cons:**
- Legacy users may see a stricter error than before.

**Effort:** Small

**Risk:** Low

---

### Option 2: Advance Legacy Catalog State After Ambiguous Append

**Approach:** Treat an ambiguous append as visible in the live legacy catalog and return `DbDurabilityAmbiguous`.

**Pros:**
- Keeps the process state closer to the appended WAL fact.

**Cons:**
- Still allows callers to continue after an ambiguous durability boundary.
- Harder to reason about than the existing PageV2 recovery-required rule.

**Effort:** Medium

**Risk:** Medium

## Recommended Action

Mirror the PageV2 structural mutation rule in the legacy `env_open_database` path: classify ambiguous `db-create` sync as `DbRecoveryRequired`, mark the environment recovery-required, and require close/reopen.

## Technical Details

**Affected files:**
- `src/env.nu`
- `src/page_engine.nu`
- `src/log.nu`
- `tests/legacy_engine_regression_test.nu` or a new legacy sync-ambiguity test

**Related components:**
- Legacy catalog replay
- WAL durability classification
- Environment recovery-required lifecycle

## Resources

- Code review finding from 2026-05-21 comprehensive local review.

## Acceptance Criteria

- [x] Legacy `db-create` sync ambiguity returns `DbRecoveryRequired`.
- [x] The environment rejects further mutating/catalog APIs until close/reopen.
- [x] Retrying `env_open_database` in the same live legacy environment after this failure cannot append a second `db-create`.
- [x] A regression test covers the legacy ambiguity path and successful recovery after reopen.

## Work Log

### 2026-05-21 - Initial Discovery

**By:** Codex

**Actions:**
- Compared PageV2 and legacy `env_open_database` handling.
- Traced `log_append_record` sync ambiguity behavior.
- Confirmed the legacy path lacks the recovery-required guard used by PageV2.

**Learnings:**
- Catalog mutations need one shared ambiguity contract across engines, even while Legacy remains the default.

### 2026-05-21 - Fixed Legacy Ambiguity Classification

**By:** Codex

**Actions:**
- Updated legacy `env_open_database` to map `DbDurabilityAmbiguous` from `db-create` append to `DbRecoveryRequired`.
- Added `tests/legacy_db_create_sync_failure_test.nu` covering same-env retry rejection and successful recovery after reopen.

**Learnings:**
- Keeping PageV2 and Legacy catalog mutation failure classes aligned keeps the public lifecycle contract simpler.
