---
status: complete
priority: p2
issue_id: "010"
tags: [code-review, performance, pagev2, btree]
dependencies: []
---

# Add Logarithmic PageV2 Read Paths

## Problem Statement

`PageV2` writes now maintain a real multilevel B+tree, but the public read/count paths still materialize full-tree snapshots. That means point reads and counts are O(n) and allocate all entries, which is surprising for a production-oriented ordered KV engine and can hide behind the very small Unit 8 benchmark corpus.

For a Berkeley DB-style ordered KV store, point lookup should follow internal pages to a leaf, and count/stats should either be explicitly approximate/derived or maintain metadata.

## Findings

- `src/page_btree.nu:3641` implements `page_btree_get` by calling `page_btree_entries_snapshot`.
- `src/page_btree.nu:3666` implements `page_btree_count` by calling `page_btree_entries_snapshot`.
- `src/page_btree.nu:1214` builds snapshots by walking the tree and decoding entries.
- Unit 8 benchmark uses only 96 records by default, so it does not expose scaling behavior near the documented 10,000-record profile.

## Proposed Solutions

### Option 1: Implement Tree-Descent Point Lookup

**Approach:** Decode internal child separators to descend to the target leaf, then binary/linear search within that leaf. Keep cursor scans snapshot-based for now.

**Pros:**
- Fixes the most important read performance issue.
- Preserves existing cursor behavior.
- Natural fit for current B+tree layout.

**Cons:**
- Needs careful separator-edge tests.
- Leaf payload decoding still allocates within one page.

**Effort:** Medium

**Risk:** Low

---

### Option 2: Maintain Record Count Metadata

**Approach:** Store/update a per-tree record count in the in-memory tree and publish it in checkpoint/root-map metadata.

**Pros:**
- Makes `database_count` cheap.
- Useful for profile bound enforcement.

**Cons:**
- Metadata must be recovered and verified.
- Count changes during COW split/delete paths need care.

**Effort:** Medium

**Risk:** Medium

---

### Option 3: Raise Benchmark Corpus Before Optimizing

**Approach:** Keep code unchanged briefly, but add benchmark runs at 1,000 and 10,000 records to quantify the current read/count costs and set thresholds.

**Pros:**
- Evidence-first.
- Helps prioritize read vs count work.

**Cons:**
- Does not fix the O(n) behavior by itself.

**Effort:** Small

**Risk:** Low

## Recommended Action

Combine Options 1 and 3, with a bounded count improvement. Make point lookup descend the B+tree to one target leaf, change count to recurse over leaf headers without value allocation, keep cursor snapshots explicit, and add a larger benchmark corpus to make future full-scan regressions visible.

## Technical Details

**Affected files:**
- `src/page_btree.nu:1214`
- `src/page_btree.nu:3641`
- `src/page_btree.nu:3666`
- `tests/page_benchmark_worker.nu`
- `docs/benchmarks.md`

**Related components:**
- PageV2 B+tree
- Public `database_get`
- Public `database_count`
- Benchmark/release gates

## Resources

- Review target: local branch `feat/pagev2-production-readiness`
- Current benchmark docs: `docs/benchmarks.md`

## Acceptance Criteria

- [x] `page_btree_get` descends the tree without building a full entries snapshot.
- [x] Separator boundary tests cover first key, last key, between-child, missing key, and multilevel tree cases.
- [x] Either `page_btree_count` is made metadata-backed or docs/tests explicitly mark it as O(n).
- [x] Benchmark corpus includes at least one larger profile run that would catch accidental full-scan point-get regressions.
- [x] `tests/run_tests.sh` and `tests/run_benchmarks.sh` pass.

## Work Log

### 2026-05-21 - Fix Implemented

**By:** Codex

**Actions:**
- Replaced snapshot-backed `page_btree_get` with B+tree descent through internal child separators to the target leaf.
- Replaced snapshot-backed `page_btree_count` with recursive leaf-header counting that avoids full value decoding; documented that it remains O(page count), not metadata-backed.
- Added `tests/page_btree_lookup_path_test.nu` for first/last/middle/missing separator-boundary lookups on a multilevel tree.
- Expanded `tests/run_benchmarks.sh` to run a larger 1,000-record corpus by default and refreshed benchmark docs with the new local output.
- Ran `tests/run_tests.sh`, `tests/run_benchmarks.sh`, `tests/run_crash_safety.sh`, and `git diff --check`.

**Learnings:**
- Point lookup was the high-value fix; cursor snapshots can remain as a stable-read choice while count metadata waits for a future format change.

### 2026-05-21 - Code Review Discovery

**By:** Codex

**Actions:**
- Reviewed PageV2 read-path implementation from the performance-oracle perspective.
- Found that point lookup and count still rely on full snapshots.

**Learnings:**
- The write path has become page-structured faster than the read path; release gates need to make that visible.

## Notes

- Cursor snapshots are acceptable for now; the immediate issue is point lookup and count behavior under the production profile.
