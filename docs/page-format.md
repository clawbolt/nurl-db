# nurl-db V2 Page Format

This is a package-owned experimental format for the opt-in `PageV2` engine. It is not Berkeley DB or Berkeley DB Java Edition compatible.

Version 1 pages are fixed-size records. The current default page size is 4096 bytes, though tests may use smaller sizes. Every page uses a 32-byte header:

| Offset | Size | Field |
|---:|---:|---|
| 0 | 4 | magic bytes `NDP2` |
| 4 | 2 | page format version, u16 big-endian |
| 6 | 2 | page type, u16 big-endian |
| 8 | 8 | page id, u64 big-endian |
| 16 | 8 | page LSN, u64 big-endian |
| 24 | 4 | payload length, u32 big-endian |
| 28 | 4 | checksum, u32 big-endian |
| 32 | N | payload bytes, followed by zero padding to the fixed page size |

Page types currently reserved:

- `1`: leaf page
- `2`: internal page
- `3`: overflow page

Current experimental payload shapes:

- legacy leaf page: `u32 entry_count`, then for each entry `u32 key_len`, key bytes, `u32 value_len`, value bytes
- current leaf page: magic `NBL2`, `u32 entry_count`, then for each entry `u32 key_len`, key bytes, a value tag, and either inline bytes or an overflow reference
- internal page: `u32 child_count`, then for each child `u64 child_page_id`, `u32 first_key_len`, first key bytes
- overflow page: magic `NOV2`, `u64 next_overflow_page_id` where `0` ends the chain, `u32 chunk_len`, chunk bytes

The internal-page shape now supports recursive multi-level trees for correctness and recovery tests. It is still not a final high-fanout B+tree page layout.

The v1 page checksum is intentionally simple while the engine is experimental: sum every byte in the fixed-size page modulo 2^32, excluding the checksum field itself. The decoder rejects bad magic, unsupported versions, unknown page types, length mismatches, page id mismatches, checksum mismatches, and non-zero padding.

Page files currently use a single `pages-v2.ndp` file under the environment home. Page id `N` is stored at byte offset `N * page_size`. The page file layer provides durable positional reads, writes, sync, truncate, close, and validation. `PageV2` checkpoint publication now flushes dirty B+tree pages into this file before writing a root-map checkpoint to the WAL.

V2 checkpoint metadata lives in the `.ndb` WAL as record type `9` (`page-checkpoint`) rather than inside the page file header. Its payload uses magic `NCP2`.

- Checkpoint payload version `1` is the historical snapshot-assisted format. It includes root/next-page metadata plus entry snapshots and remains readable for compatibility tests.
- Checkpoint payload version `2` is the legacy root-map format. It records page size, next ids, page-file identity, and per-database root/next-page metadata. It does not contain entry snapshots and remains readable for compatibility.
- Checkpoint payload version `3` is the previous root-map format. It adds an environment-wide page allocation frontier before the page-file identity so all named databases share a single non-overlapping page-id space inside `pages-v2.ndp`.
- Checkpoint payload version `4` is the current root-map format. It adds a checkpoint-safe free-page id list after the allocation frontier and before the page-file identity. Pages retired by writes are not reusable until a version `4` checkpoint has flushed the new roots and synced the checkpoint record.

Recovery loads the newest valid checkpoint. For root-map versions `2`, `3`, and `4`, it validates `pages-v2.ndp`, reads each referenced root page and current leaf children from the page file, rejects bad page magic/checksum/id/version/LSN, restores pending pre-checkpoint transactions, then replays WAL records after the checkpoint. Recovery never falls back to snapshot entries when a root map fails page-file validation.

The current v2 format is a crash-safety milestone, not a production performance format. It has an environment-scoped page-id allocator primitive for named database tree construction, overflow chains for large values, checkpoint-published free-page reuse, conservative leaf/internal sibling merge/redistribution, and a no-mergeable-sibling space policy verifier, but no cleaner-driven page compaction or record-level cleaner yet. See `docs/production-v2.md` for the supported boundary.
