# nurl-db WAL Format

This is a package-owned experimental format. It is not Berkeley DB or Berkeley DB Java Edition compatible.

Version 1 log records use a 40-byte header:

| Offset | Size | Field |
|---:|---:|---|
| 0 | 4 | magic bytes `NDB1` |
| 4 | 2 | format version, u16 big-endian |
| 6 | 2 | record type, u16 big-endian |
| 8 | 8 | LSN, u64 big-endian |
| 16 | 8 | transaction id, u64 big-endian |
| 24 | 8 | database id, u64 big-endian |
| 32 | 4 | payload length, u32 big-endian |
| 36 | 4 | checksum, u32 big-endian |
| 40 | N | payload bytes |

Record types currently reserved:

- `1`: put
- `2`: delete
- `3`: checkpoint
- `4`: commit
- `5`: abort
- `6`: database create
- `7`: database delete
- `8`: transaction begin
- `9`: v2 page checkpoint

Payload v1 shapes:

- put: `u32 key_len`, key bytes, `u32 value_len`, value bytes
- delete: `u32 key_len`, key bytes
- checkpoint: `u64 next_database_id`, `u64 next_transaction_id`, `u32 database_count`, then for each database: `u64 database_id`, `u32 name_len`, name bytes, `u32 entry_count`, then each entry as `u32 key_len`, key bytes, `u32 value_len`, value bytes
- database create: `u64 database_id`, `u32 name_len`, UTF-8 name bytes
- transaction begin/commit/abort: empty payload; the transaction id lives in the record header
- v2 page checkpoint version 1: magic `NCP2`, `u16 version=1`, `u16 reserved`, `u64 page_size`, `u64 next_database_id`, `u64 next_transaction_id`, `u32 database_count`, then for each database: `u64 database_id`, `u64 root_page_id`, `u64 next_page_id`, `u32 name_len`, name bytes, `u32 entry_count`, then each entry as `u32 key_len`, key bytes, `u32 value_len`, value bytes
- v2 page checkpoint version 2: magic `NCP2`, `u16 version=2`, `u16 reserved`, `u64 page_size`, `u64 next_database_id`, `u64 next_transaction_id`, `u32 page_file_identity_len`, page-file identity bytes, `u32 database_count`, then for each database: `u64 database_id`, `u64 root_page_id`, `u64 next_page_id`, `u32 name_len`, name bytes
- v2 page checkpoint version 3: magic `NCP2`, `u16 version=3`, `u16 reserved`, `u64 page_size`, `u64 next_database_id`, `u64 next_transaction_id`, `u64 global_next_page_id`, `u32 page_file_identity_len`, page-file identity bytes, `u32 database_count`, then for each database: `u64 database_id`, `u64 root_page_id`, `u64 next_page_id`, `u32 name_len`, name bytes
- v2 page checkpoint version 4: magic `NCP2`, `u16 version=4`, `u16 reserved`, `u64 page_size`, `u64 next_database_id`, `u64 next_transaction_id`, `u64 global_next_page_id`, `u32 free_page_count`, then each free page id as `u64`, `u32 page_file_identity_len`, page-file identity bytes, `u32 database_count`, then for each database: `u64 database_id`, `u64 root_page_id`, `u64 next_page_id`, `u32 name_len`, name bytes

The v1 checksum is intentionally simple while the engine is experimental: sum every byte in the header prefix and payload modulo 2^32. Later storage work may replace this with a stronger checksum, guarded by the format version.

Bindings are not separate record types. `src/bind.nu` maps strings and integers into the raw key/value byte buffers used by put/delete records. Integer bindings currently use 8-byte big-endian values and only promise cursor ordering for non-negative integers encoded through that helper.

The experimental v2 page engine uses a separate fixed-page format documented in `docs/page-format.md`. The `.ndb` WAL format remains append-only record storage; page files use their own magic, version, page ids, and checksums. Version `4` page checkpoints publish durable page-file roots, the environment-wide allocation frontier, and checkpoint-safe reusable page ids; versions `1`, `2`, and `3` are kept only as compatibility bridges.

Durability and recovery guarantees for the opt-in v2 engine are summarized in `docs/production-v2.md`. `Sync` is the only current mode used for crash-safety claims; `WriteNoSync` and `NoSync` intentionally weaken the durable-commit promise.
