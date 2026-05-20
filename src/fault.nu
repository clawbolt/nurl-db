// nurl-db/src/fault.nu — fault injection vocabulary.
//
// The actual fault state/functions live in errors.nu for now because NURL's
// current compiler has a low import-graph lexer limit. Keep this file as the
// package-owned fault surface while the implementation remains in the shared
// base module that every storage layer already imports.

$ `nurl-db/src/errors.nu`
