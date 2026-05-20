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

Current experimental payload shapes:

- leaf page: `u32 entry_count`, then for each entry `u32 key_len`, key bytes, `u32 value_len`, value bytes
- internal page: `u32 child_count`, then for each child `u64 child_page_id`, `u32 first_key_len`, first key bytes

The first internal-page shape is enough for the initial root-split milestone and cursor traversal tests. It is not a final high-fanout B+tree page layout.

The v1 page checksum is intentionally simple while the engine is experimental: sum every byte in the fixed-size page modulo 2^32, excluding the checksum field itself. The decoder rejects bad magic, unsupported versions, unknown page types, length mismatches, page id mismatches, checksum mismatches, and non-zero padding.

Page files currently use a single `pages-v2.ndp` file under the environment home. Page id `N` is stored at byte offset `N * page_size`. The page file layer only provides durable positional reads, writes, sync, truncate, close, and validation. B+tree structure, page allocation, checkpoint publication, and recovery semantics are intentionally left to later v2 units.

V2 checkpoint metadata lives in the `.ndb` WAL as record type `9` (`page-checkpoint`) rather than inside the page file header. Its payload uses magic `NCP2` and records the catalog, per-database root/next-page metadata, and a snapshot of entries for the current experimental recovery path. Recovery keeps transaction write sets that were pending at the checkpoint boundary so a later commit can still become visible. The snapshot portion keeps recovery deterministic while the project is still proving WAL ordering; a later page-file reload unit can narrow recovery to durable root maps once global page allocation and page-file ownership are finalized.

The current v2 format is a crash-safety milestone, not a production performance format. It has no freelist, overflow pages, merge/rebalance, page reuse, or record-level cleaner yet. See `docs/production-v2.md` for the supported boundary.
