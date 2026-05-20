---
status: complete
priority: p2
issue_id: "009"
tags: [code-review, production-profile, validation, pagev2]
dependencies: []
---

# Enforce Limited Production Profile Bounds

## Problem Statement

Unit 8 documents a limited production profile with maximum record, key, and value sizes, but those limits are constants and documentation only. The public write paths do not enforce them when `EnvConfig.production = T`. A caller can open the named production profile and silently run outside the documented support envelope.

This weakens the production-readiness claim because the runtime cannot prevent accidental unsupported usage.

## Findings

- `src/config.nu:34` defines `page_v2_limited_production_max_records`.
- `src/config.nu:36` defines `page_v2_limited_production_max_key_bytes`.
- `src/config.nu:38` defines `page_v2_limited_production_max_value_bytes`.
- The only references to these constants are docs/tests/benchmark printing; no write path enforces them.
- `src/env.nu:1285` `database_put` and `src/env.nu:1225` `transaction_put` accept arbitrary key/value vectors subject only to lower-level page format limits.

## Proposed Solutions

### Option 1: Enforce Bounds in PageV2 Production Write Paths

**Approach:** Add a production-profile guard before `transaction_put`/autocommit put applies PageV2 writes. Reject keys larger than 256 bytes, values larger than 4096 bytes, and inserts that would exceed 10,000 visible records.

**Pros:**
- Runtime behavior matches documented support.
- Prevents accidental unsupported production use.
- Direct tests can prove the profile.

**Cons:**
- Record-count checks need to distinguish update from insert.
- Adds validation branches to hot write path.

**Effort:** Medium

**Risk:** Low

---

### Option 2: Rename Bounds as Advisory Only

**Approach:** Keep runtime behavior unchanged but rewrite docs/config names to make bounds clearly advisory benchmark parameters, not enforced production limits.

**Pros:**
- Minimal code change.
- Avoids write-path overhead.

**Cons:**
- Weakens production profile credibility.
- Users can still accidentally exceed support assumptions.

**Effort:** Small

**Risk:** Low

---

### Option 3: Add Configurable Limits

**Approach:** Extend `EnvConfig` with explicit max records/key/value fields, defaulting to the limited production profile when `production = T`.

**Pros:**
- Flexible for future profile expansion.
- Clear API-level contract.

**Cons:**
- Larger config/API change.
- Needs compatibility documentation.

**Effort:** Large

**Risk:** Medium

## Recommended Action

Use Option 1. Enforce the named limited-production profile in `PageV2` production write paths before lock acquisition and WAL append. Keep non-production `PageV2` behavior unchanged as the explicit experimental escape hatch.

## Technical Details

**Affected files:**
- `src/config.nu:34`
- `src/env.nu:1225`
- `src/env.nu:1285`
- `tests/default_engine_policy_test.nu`
- Add dedicated production-boundary tests.

**Related components:**
- Limited production profile
- Release gates
- Benchmark support bounds

## Resources

- Review target: local branch `feat/pagev2-production-readiness`
- `docs/benchmarks.md` - documents current bounds
- `docs/release-gates.md` - defines limited production profile

## Acceptance Criteria

- [x] Production `PageV2` rejects key sizes above the documented max.
- [x] Production `PageV2` rejects value sizes above the documented max.
- [x] Production `PageV2` rejects inserts beyond the documented record max while allowing updates within the existing count.
- [x] Non-production experimental mode behavior is either unchanged or explicitly documented.
- [x] Docs and tests agree on whether limits are enforced or advisory.

## Work Log

### 2026-05-21 - Fix Implemented

**By:** Codex

**Actions:**
- Added `PageV2` production bounds checks for key size, value size, and projected record count before write lock/WAL work.
- Included current transaction net writes in the record-count projection so updates and delete-then-insert replacements are handled correctly.
- Added `tests/page_production_bounds_test.nu` for key, value, record-count, update-at-limit, transaction replacement, and non-production behavior.
- Updated README and production docs to state that the bounds are enforced with `DbProductionProfile`.
- Ran `tests/run_tests.sh`, `tests/run_crash_safety.sh`, and `git diff --check`.

**Learnings:**
- A production profile needs runtime guardrails at the API boundary; docs-only bounds are too easy to violate accidentally.

### 2026-05-21 - Code Review Discovery

**By:** Codex

**Actions:**
- Checked usage of Unit 8 profile constants.
- Confirmed they are not used by public write paths.

**Learnings:**
- Production profile names should be executable contracts whenever possible.

## Notes

- This finding is about profile honesty, not a current page-format corruption bug.
