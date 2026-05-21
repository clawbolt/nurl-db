// nurl-db/src/txn_runtime.nu — shared transaction lifecycle helpers.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/lock.nu`
$ `nurl-db/src/txn.nu`

@ txn_runtime_state Transaction tx → *TransactionState {
    ^ # *TransactionState . tx ctl
}

@ txn_runtime_require_active *TransactionState txs → !v NurlDbErr {
    ? ! . txs active {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbTxnClosed } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ txn_runtime_acquire_write_lock LockTable locks *TransactionState txs i db_id ( Vec u ) key → !v NurlDbErr {
    ^ ( lock_acquire locks . txs id db_id key )
}

@ txn_runtime_release_active_locks LockTable locks *TransactionState txs → v {
    ? . txs active {
        ( lock_release_txn locks . txs id )
    } {}
}

@ txn_runtime_close_after_append_failure LockTable locks *TransactionState txs → v {
    ( lock_release_txn locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}

@ txn_runtime_close_after_commit_apply_failure LockTable locks *TransactionState txs → v {
    ( lock_release_txn locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}

@ txn_runtime_close_after_sync_ambiguity LockTable locks *TransactionState txs → v {
    ( lock_release_txn locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}

@ txn_runtime_close_success LockTable locks *TransactionState txs → v {
    ( lock_release_txn locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}

@ txn_runtime_close_abort LockTable locks *TransactionState txs → v {
    ( txn_runtime_close_success locks txs )
}

@ txn_runtime_close_after_storage_failure LockTable locks *TransactionState txs → v {
    ( txn_runtime_close_after_append_failure locks txs )
}
