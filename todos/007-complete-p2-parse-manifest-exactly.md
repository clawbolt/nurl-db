---
status: complete
priority: p2
issue_id: "007"
tags: [code-review, compatibility, manifest, security, pagev2]
dependencies: []
---

# Parse Production Manifest Exactly

## Problem Statement

Production manifest validation currently uses substring checks. That allows malformed or contradictory manifest files to pass if they contain the expected tokens anywhere in the file. For a production boundary, the manifest is the on-disk identity contract; it should be parsed as exact key/value lines with duplicate and unknown-critical-field handling.

## Findings

- `src/env.nu:245` starts `manifest_identity_matches`.
- `src/env.nu:250`, `src/env.nu:256`, and `src/env.nu:259` use `string_contains` for identity fields rather than exact line parsing.
- `src/verify.nu:42` repeats the same substring-based validation in `verify_home`.
- A file containing both `page-size=8192` and a stray `page-size=4096` token would pass the current page-size check.

## Proposed Solutions

### Option 1: Add a Shared Manifest Parser

**Approach:** Move manifest parsing into a package-owned helper that reads exact `key=value` lines, rejects duplicate critical keys, validates the header line, and returns a typed manifest identity record.

**Pros:**
- One source of truth for `env_open` and `verify_home`.
- Tight compatibility semantics.
- Easy to extend for future manifest versions.

**Cons:**
- Requires a small parsing helper in NURL.
- Needs malformed-manifest tests.

**Effort:** Medium

**Risk:** Low

---

### Option 2: Minimal Exact-Line Validation

**Approach:** Keep manifest helpers in `env.nu`, but validate exact full-line membership for each required line and reject contradictory critical lines.

**Pros:**
- Smaller patch.
- Directly fixes the current weakness.

**Cons:**
- Duplicates parsing rules if `verify_home` keeps separate logic.
- Less flexible for future manifest versions.

**Effort:** Small

**Risk:** Low

---

### Option 3: Include a Manifest Checksum

**Approach:** Add exact parsing plus a checksum over manifest identity fields.

**Pros:**
- Stronger corruption detection.

**Cons:**
- Requires format/version migration policy.
- More than needed for this issue.

**Effort:** Large

**Risk:** Medium

## Recommended Action

Implemented Option 1 in the existing env/verify boundary. Manifest validation now parses exact newline-delimited identity lines and both `env_open` and `verify_home` share the same validation helper.

## Technical Details

**Affected files:**
- `src/env.nu:245` - production manifest identity matching
- `src/verify.nu:42` - operational manifest verification
- `src/manifest.nu` - current stub could become the shared parser module
- `tests/manifest_test.nu`
- `tests/compatibility_policy_test.nu`

**Related components:**
- Compatibility policy
- Production profile guard
- Verify/backup/restore workflows

## Resources

- Review target: local branch `feat/pagev2-production-readiness`
- Compatibility docs: `docs/compatibility.md`

## Acceptance Criteria

- [x] Manifest validation parses exact key/value lines.
- [x] Duplicate or contradictory critical keys fail validation.
- [x] `env_open` and `verify_home` share the same manifest validation logic.
- [x] Tests cover hidden expected-token, duplicate-key, wrong-engine, wrong-durability, wrong-page-size, and bad-state manifests.
- [x] `tests/run_tests.sh` passes.

## Work Log

### 2026-05-21 - Fix Implemented

**By:** Codex

**Actions:**
- Replaced substring-based manifest identity checks in `src/env.nu` with exact ordered line validation.
- Updated `src/verify.nu` to use the same PageV2 production manifest identity helper as `env_open`.
- Added `tests/manifest_exact_test.nu` covering hidden expected-token, duplicate key, wrong engine, wrong durability, wrong page size, and bad state cases through both open and verify paths.
- Ran `tests/run_tests.sh` and `git diff --check`.

**Learnings:**
- Keeping manifest validation exact and shared makes the compatibility policy executable instead of purely documentary.

### 2026-05-21 - Code Review Discovery

**By:** Codex

**Actions:**
- Reviewed manifest identity checks from security and compatibility perspectives.
- Found substring matching in both open-time and verify-time validation.

**Learnings:**
- The production manifest should be treated like a structured format, not diagnostic text.

## Notes

- This is not about supporting arbitrary future manifests; it is about refusing ambiguous current manifests.
