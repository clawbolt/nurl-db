// nurl-db/src/txn_runtime.nu — shared transaction lifecycle helpers.

$ `nurl-db/src/lock.nu`
$ `nurl-db/src/txn.nu`

@ txn_runtime_state Transaction tx → *TransactionState {
    ^ # *TransactionState . tx ctl
}

@ txn_runtime_close_after_storage_failure LockTable locks *TransactionState txs → v {
    ( lock_release_txn locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}

@ txn_runtime_close_success LockTable locks *TransactionState txs → v {
    ( lock_release_txn locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}
