---
status: complete
priority: p2
issue_id: "013"
tags: [code-review, reliability, api, pagev2]
dependencies: []
---

# Do Not Hide PageV2 Read Corruption

## Problem Statement

Several PageV2 read surfaces collapse internal storage errors into ordinary empty/not-found results. A missing page, bad page kind, decode failure, or recovery-required live state can therefore look identical to an absent key or empty cursor.

For a storage engine, silently serving absence for internal corruption is dangerous because callers may make destructive decisions based on a false "not found" result.

## Findings

- `src/page_btree.nu:833` through `src/page_btree.nu:849` turns `page_cache_get_clone` and internal decode failures into `F(vec_new)` instead of a `NurlDbErr`.
- `src/page_catalog.nu:322` through `src/page_catalog.nu:328` returns not-found when the database tree lookup fails.
- `src/env.nu:1062` through `src/env.nu:1068` exposes `database_get` as an infallible optional value and does not check `recovery_required`.
- `src/cursor.nu:32` through `src/cursor.nu:44` creates a cursor even when `page_cursor_open` fails, then falls back to empty legacy-style behavior for PageV2.

## Proposed Solutions

### Option 1: Add Fallible Read APIs and Route Production Code Through Them

**Approach:** Introduce fallible variants such as `database_get_checked`, `database_count_checked`, and `cursor_open_checked` returning `!… NurlDbErr`. Keep existing infallible APIs as convenience wrappers with explicit documentation.

**Pros:**
- Preserves compatibility while giving production users a reliable surface.
- Lets internal production paths fail closed on corruption.

**Cons:**
- Adds API surface.
- Existing callers must opt into the safer path unless defaults change later.

**Effort:** Medium

**Risk:** Medium

---

### Option 2: Mark Environment Recovery-Required on Read-Path Structural Errors

**Approach:** When PageV2 read helpers hit structural errors, mark the environment recovery-required and make subsequent operations fail closed where the API can express errors.

**Pros:**
- Reduces the chance of continuing with a broken live tree.

**Cons:**
- Current `database_get` and cursor APIs still cannot return the original error.
- Requires threading env state deeper into read helpers.

**Effort:** Medium

**Risk:** Medium

## Recommended Action

Add checked read APIs that preserve the existing compatibility API but expose PageV2 structural/recovery errors to production callers.

## Technical Details

**Affected files:**
- `src/env.nu`
- `src/page_engine.nu`
- `src/page_catalog.nu`
- `src/page_btree.nu`
- `src/cursor.nu`
- `src/page_cursor.nu`

**Related components:**
- PageV2 corruption handling
- Public API error model
- Recovery-required lifecycle

## Resources

- Code review finding from 2026-05-21 comprehensive local review.

## Acceptance Criteria

- [x] PageV2 has at least one production-usable read path that returns structural/recovery errors.
- [x] Tests prove missing/corrupt pages are not reported as ordinary absent keys on the checked path.
- [x] Cursor open failures for PageV2 are observable to callers through a checked API or equivalent production gate.
- [x] Documentation clearly distinguishes compatibility infallible reads from production-safe checked reads.

## Work Log

### 2026-05-21 - Initial Discovery

**By:** Codex

**Actions:**
- Traced PageV2 point read, count, and cursor paths from `env.nu` down into `page_btree.nu`.
- Confirmed storage errors are converted to empty optional values in multiple layers.

**Learnings:**
- The current optional read API is convenient, but it is too weak to carry production storage-health semantics by itself.

### 2026-05-21 - Added Checked Read Surface

**By:** Codex

**Actions:**
- Added `DbValue`, `database_get_checked`, and `cursor_open_checked`.
- Added checked PageV2 read plumbing through page engine, catalog, and B+tree descent.
- Added a corruption regression test showing unchecked reads remain compatibility-friendly while checked reads surface `DbBadPageType`.

**Learnings:**
- Keeping the old optional reads as wrappers lets existing examples continue to work while production code gets a fail-closed path.
