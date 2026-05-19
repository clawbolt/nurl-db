# nurl-db Architecture

nurl-db is a clean-room, JE-style embedded key/value store experiment written in NURL. It is not Berkeley DB Java Edition compatible, and it does not use Oracle source code, file formats, or tests.

All paths in this package assume the workspace root contains both `nurl-repo/` and `nurl-db/`. Until NURL package imports become file-relative or package-relative, tests and examples should be launched through scripts that create a temporary import root containing `stdlib -> nurl-repo/stdlib` and `nurl-db -> nurl-db`, then invoke `nurl-repo/build/nurlc` from that import root.

The first package layer contains only shared vocabulary:

- `src/errors.nu`: package-owned error enum and messages
- `src/config.nu`: environment configuration and durability policy names
- `src/format.nu`: versioned log record header, payload helpers, checksum, encode/decode
- `src/db.nu`: public umbrella import

The storage layers planned after this scaffold are log manager, environment catalog, in-memory B+tree, transactions, checkpoint/recovery, cleaner, and bindings.
