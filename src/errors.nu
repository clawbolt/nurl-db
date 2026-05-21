// nurl-db/src/errors.nu — package-owned errors.
//
// These errors intentionally describe nurl-db's clean-room format and
// storage behavior rather than mirroring Berkeley DB Java Edition
// exception classes.

: | NurlDbErr {
    DbIo
    DbBadMagic
    DbUnsupportedVersion
    DbLengthMismatch
    DbChecksumMismatch
    DbBadRecordType
    DbBadFormat
    DbLockConflict
    DbTxnClosed
    DbEnvOpen
    DbHandleOpen
    DbEngineUnavailable
    DbBadPageType
    DbPageTooLarge
    DbPageIdMismatch
    DbProductionProfile
    DbManifestMismatch
    DbDurabilityAmbiguous
    DbRecoveryRequired
    DbBackupTargetExists
    DbBackupRequiresClosed
    DbVerifyFailed
}

@ ndb_err_msg NurlDbErr e → s {
    ^ ?? e {
        DbIo → `i/o error`
        DbBadMagic → `bad magic`
        DbUnsupportedVersion → `unsupported version`
        DbLengthMismatch → `length mismatch`
        DbChecksumMismatch → `checksum mismatch`
        DbBadRecordType → `bad record type`
        DbBadFormat → `bad format`
        DbLockConflict → `lock conflict`
        DbTxnClosed → `transaction closed`
        DbEnvOpen → `environment already open`
        DbHandleOpen → `child handle still open`
        DbEngineUnavailable → `storage engine unavailable`
        DbBadPageType → `bad page type`
        DbPageTooLarge → `page payload too large`
        DbPageIdMismatch → `page id mismatch`
        DbProductionProfile → `unsupported production profile`
        DbManifestMismatch → `environment manifest mismatch`
        DbDurabilityAmbiguous → `durability ambiguous`
        DbRecoveryRequired → `recovery required`
        DbBackupTargetExists → `backup target exists`
        DbBackupRequiresClosed → `backup requires closed environment`
        DbVerifyFailed → `verification failed`
    }
}

// Deterministic test-only fault injection state. Kept in this always-loaded
// module so production I/O layers can use hooks without expanding NURL's import
// graph past the compiler's current lexer limit.

: ~ i __fault_point 0
: ~ i __fault_after 0
: ~ i __fault_seen 0

@ fault_none → i { ^ 0 }
@ fault_wal_append → i { ^ 1 }
@ fault_wal_sync → i { ^ 2 }
@ fault_page_write → i { ^ 3 }
@ fault_page_sync → i { ^ 4 }
@ fault_checkpoint_append → i { ^ 5 }
@ fault_checkpoint_sync → i { ^ 6 }
@ fault_recovery_read → i { ^ 7 }
@ fault_tail_truncate → i { ^ 8 }
@ fault_close → i { ^ 9 }
@ fault_page_flush → i { ^ 10 }
@ fault_commit_apply → i { ^ 11 }
@ fault_cleaner_delete → i { ^ 12 }
@ fault_manifest_write → i { ^ 13 }
@ fault_lock_cleanup → i { ^ 14 }
@ fault_backup → i { ^ 15 }

@ fault_reset → v {
    = __fault_point ( fault_none )
    = __fault_after 0
    = __fault_seen 0
}

@ fault_fail_next i point → v {
    = __fault_point point
    = __fault_after 0
    = __fault_seen 0
}

@ fault_fail_after i point i after_count → v {
    = __fault_point point
    = __fault_after after_count
    = __fault_seen 0
}

@ fault_should_fail i point → b {
    ? | == __fault_point ( fault_none ) != __fault_point point {
        ^ F
    } {}
    ? >= __fault_seen __fault_after {
        ( fault_reset )
        ^ T
    } {}
    = __fault_seen + __fault_seen 1
    ^ F
}
