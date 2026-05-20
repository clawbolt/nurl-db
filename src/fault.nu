// nurl-db/src/fault.nu — fault injection vocabulary.
//
// The actual fault state/functions live in errors.nu for now because NURL's
// current compiler has a low import-graph lexer limit. Keep this file as the
// package-owned fault surface while the implementation remains in the shared
// base module that every storage layer already imports.

$ `nurl-db/src/errors.nu`

@ fault_point_name i point → s {
    ? == point ( fault_none ) { ^ `none` } {}
    ? == point ( fault_wal_append ) { ^ `wal-append` } {}
    ? == point ( fault_wal_sync ) { ^ `wal-sync` } {}
    ? == point ( fault_page_write ) { ^ `page-write` } {}
    ? == point ( fault_page_sync ) { ^ `page-sync` } {}
    ? == point ( fault_checkpoint_append ) { ^ `checkpoint-append` } {}
    ? == point ( fault_checkpoint_sync ) { ^ `checkpoint-sync` } {}
    ? == point ( fault_recovery_read ) { ^ `recovery-read` } {}
    ? == point ( fault_tail_truncate ) { ^ `tail-truncate` } {}
    ? == point ( fault_close ) { ^ `close` } {}
    ? == point ( fault_page_flush ) { ^ `page-flush` } {}
    ? == point ( fault_commit_apply ) { ^ `commit-apply` } {}
    ? == point ( fault_cleaner_delete ) { ^ `cleaner-delete` } {}
    ? == point ( fault_manifest_write ) { ^ `manifest-write` } {}
    ? == point ( fault_lock_cleanup ) { ^ `lock-cleanup` } {}
    ? == point ( fault_backup ) { ^ `backup` } {}
    ^ `unknown`
}

@ fault_point_count → i {
    ^ 16
}
