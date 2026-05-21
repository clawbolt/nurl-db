---
status: complete
priority: p1
issue_id: "006"
tags: [code-review, data-integrity, durability, pagev2, recovery]
dependencies: []
---

# Handle PageV2 Database-Create Sync Ambiguity

## Problem Statement

`PageV2` treats transaction commit sync ambiguity carefully, but named database creation does not get the same protection. If `env_open_database` appends a `db-create` record and the WAL append returns `DbDurabilityAmbiguous` after the record bytes have been written, the live catalog is not updated and the environment remains usable. A retry in the same process can append another create record for the same name with a different database id, while recovery later can see both log facts.

This is a data-integrity issue because named database identity is part of the durable catalog. Production mode should not allow the in-memory catalog and durable WAL to diverge after an ambiguous sync boundary.

## Findings

- `src/env.nu:1144` chooses the next PageV2 database id from the live catalog.
- `src/env.nu:1146` appends the `ndb_record_db_create` record.
- `src/env.nu:1149` returns any append error directly, including `DbDurabilityAmbiguous`, without updating the catalog, closing/requiring recovery, or blocking further mutations.
- `src/log.nu:575` can return `DbDurabilityAmbiguous` after the record has been appended and `next_lsn/current_offset` have advanced.
- Transaction commit has a special ambiguity path at `src/env.nu:1373`, but database create does not.

## Proposed Solutions

### Option 1: Mark Environment Recovery-Required on Ambiguous Db Create

**Approach:** When PageV2 `env_open_database` receives `DbDurabilityAmbiguous` from the `db-create` append, set `recovery_required = T`, return `DbRecoveryRequired` or `DbDurabilityAmbiguous`, and reject later mutating APIs until close/reopen.

**Pros:**
- Matches the conservative post-commit apply failure posture.
- Avoids duplicate db ids/names from same-process retries.
- Small, targeted fix.

**Cons:**
- Caller must reopen after an ambiguous database-create attempt.
- Needs tests for current-process retry and reopen behavior.

**Effort:** Small

**Risk:** Low

---

### Option 2: Apply Live Catalog and Return Ambiguous

**Approach:** If append returns `DbDurabilityAmbiguous`, apply the catalog create in memory, return `DbDurabilityAmbiguous`, and make repeated `env_open_database(name)` return the existing id.

**Pros:**
- Keeps live process consistent with the visible WAL append.
- Avoids requiring recovery for this narrower case.

**Cons:**
- Still leaves caller without a clean success contract.
- More subtle API behavior than recovery-required.

**Effort:** Medium

**Risk:** Medium

---

### Option 3: Make Db Create Non-Sync Until Commit-Like Boundary

**Approach:** Move named database creation behind an explicit catalog transaction/commit path with the same ambiguity handling as normal transactions.

**Pros:**
- Long-term cleaner catalog mutation model.
- Extensible to future catalog operations.

**Cons:**
- Larger architectural change.
- More work than needed for the immediate P1.

**Effort:** Large

**Risk:** Medium

## Recommended Action

Implemented Option 1. PageV2 database creation now marks the environment recovery-required when the create record hits a durable sync ambiguity, preventing same-process retry from appending a second catalog fact before recovery.

## Technical Details

**Affected files:**
- `src/env.nu:1134` - PageV2 `env_open_database` catalog create path
- `src/log.nu:575` - sync ambiguity after WAL append
- `tests/` - add a PageV2 db-create sync ambiguity regression test

**Related components:**
- PageV2 catalog recovery
- Production durability profile
- Named database id allocation

## Resources

- Review target: local branch `feat/pagev2-production-readiness`
- Related pattern: transaction commit ambiguity handling in `src/env.nu:1373`

## Acceptance Criteria

- [x] A fault-injection test forces `fault_wal_sync` during PageV2 `env_open_database`.
- [x] Same-process retry cannot create a second database id for the same name after ambiguous create.
- [x] Reopen/recovery yields a single named database mapping.
- [x] Later mutating APIs are blocked if the chosen fix marks the environment recovery-required.
- [x] `tests/run_tests.sh` and `tests/run_crash_safety.sh` pass.

## Work Log

### 2026-05-21 - Fix Implemented

**By:** Codex

**Actions:**
- Updated `src/env.nu` so PageV2 `env_open_database` maps `DbDurabilityAmbiguous` during `db-create` append to `DbRecoveryRequired` and sets `recovery_required`.
- Added `tests/page_db_create_sync_failure_test.nu` to force `fault_wal_sync` during database create, verify retry is blocked, and verify reopen recovers the named database.
- Ran `tests/run_tests.sh`, `tests/run_crash_safety.sh`, and `git diff --check`.

**Learnings:**
- Catalog mutations need the same ambiguous-durability posture as user transaction commits.

### 2026-05-21 - Code Review Discovery

**By:** Codex

**Actions:**
- Compared PageV2 catalog create error handling with transaction commit ambiguity handling.
- Identified that `DbDurabilityAmbiguous` is returned directly from `env_open_database`.
- Traced recovery implications for duplicate durable `db-create` records.

**Learnings:**
- Production durability semantics need to cover catalog mutations, not only user record commits.

## Notes

- Treat this as blocking before broader production use or branch merge.
