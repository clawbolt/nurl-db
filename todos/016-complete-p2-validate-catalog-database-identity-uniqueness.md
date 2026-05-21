---
status: complete
priority: p2
issue_id: "016"
tags: [code-review, integrity, recovery, pagev2, legacy-engine]
dependencies: []
---

# Validate Catalog Database Identity Uniqueness

## Problem Statement

Catalog recovery and verification do not consistently enforce a one-to-one mapping between database ids and database names. PageV2 verification checks page ownership and tree structure, but it does not reject duplicate database ids or names. Legacy replay adds catalog entries by name only, so duplicate ids with different names can coexist after malformed or contradictory `db-create` records.

This can make different database handles alias the same logical id or make one id resolve to different names depending on lookup path.

## Findings

- `src/page_catalog.nu:263` through `src/page_catalog.nu:267` treats an existing db id as success without checking that the existing name matches.
- `src/page_catalog.nu:382` through `src/page_catalog.nu:421` verifies tree/page ownership but does not check duplicate ids or duplicate names.
- `src/page_catalog.nu:786` loads root-map entries with `__page_catalog_add_tree` directly, without duplicate identity validation.
- `src/legacy_engine.nu:44` through `src/legacy_engine.nu:50` prevents duplicate names but not duplicate ids.
- `src/env.nu:405` through `src/env.nu:408` legacy replay accepts each `db-create` and then ensures a store by id.

## Proposed Solutions

### Option 1: Enforce Catalog Identity Invariants During Add/Ensure

**Approach:** Make catalog add/ensure helpers reject an existing id with a different name and an existing name with a different id for both PageV2 and Legacy.

**Pros:**
- Prevents bad identity state from entering live catalogs.
- Localizes validation near mutation boundaries.

**Cons:**
- Requires changing helper signatures that currently return `v`.

**Effort:** Medium

**Risk:** Medium

---

### Option 2: Add Verification-Only Detection First

**Approach:** Extend PageV2 and legacy recovery verification to detect duplicate ids/names and fail recovery or verify operations.

**Pros:**
- Smaller first step.
- Improves corruption detection immediately.

**Cons:**
- Does not prevent all live construction paths unless paired with add-time validation.

**Effort:** Small to Medium

**Risk:** Low

## Recommended Action

To be filled during triage.

## Technical Details

**Affected files:**
- `src/page_catalog.nu`
- `src/page_catalog_verify.nu`
- `src/legacy_engine.nu`
- `src/env.nu`
- Catalog corruption/replay tests

**Related components:**
- Named database catalog
- WAL replay
- Root-map checkpoint loading
- Verify/salvage/stats paths

## Resources

- Code review finding from 2026-05-21 comprehensive local review.

## Acceptance Criteria

- [x] PageV2 rejects duplicate database ids with different names.
- [x] PageV2 rejects duplicate database names with different ids.
- [x] Legacy replay rejects or safely handles duplicate ids with different names.
- [x] `verify_home` catches duplicate identity state in recovered catalogs.
- [x] Regression tests cover duplicate id/name payloads or replay records.

## Work Log

### 2026-05-21 - Initial Discovery

**By:** Codex

**Actions:**
- Reviewed PageV2 catalog add/load/verify paths and legacy replay helpers.
- Found uniqueness checks for page ownership but not for database identity ownership.

**Learnings:**
- Page ownership invariants are strong; database identity invariants need the same treatment.

### 2026-05-21 - Completed

**By:** Codex

**Actions:**
- Added PageV2 database identity validation for id/name conflicts at ensure/load boundaries and in catalog verification.
- Made legacy catalog add return an error on duplicate id/name contradictions and propagated that through checkpoint/replay/open paths.
- Added PageV2 duplicate identity payload and Legacy duplicate db-create replay regressions.

**Learnings:**
- Page ownership and database identity are separate invariants; both need to be checked during recovery, not just during normal API creation.
