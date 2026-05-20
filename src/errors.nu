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
    }
}
