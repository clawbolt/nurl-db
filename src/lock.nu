// nurl-db/src/lock.nu — deterministic no-wait record locks.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/tree.nu`

: LockEntry {
    i txn_id
    i db_id
    ( Vec u ) key
}

: LockTable {
    ( Vec LockEntry ) entries
}

@ lock_table_new → LockTable {
    ^ @ LockTable { ( vec_new [LockEntry] ) }
}

@ __lock_entry_free LockEntry e → v {
    ( vec_free [u] . e key )
}

@ lock_table_free LockTable lt → v {
    ( vec_free_with [LockEntry] . lt entries \ LockEntry e → v { ( __lock_entry_free e ) } )
}

@ lock_acquire LockTable lt i txn_id i db_id ( Vec u ) key → !v NurlDbErr {
    : i n ( vec_len [LockEntry] . lt entries )
    : ~ i k 0
    ~ < k n {
        : ?LockEntry got ( vec_get [LockEntry] . lt entries k )
        ?? got {
            T e → {
                ? & == . e db_id db_id ( bytes_eq . e key key ) {
                    ? == . e txn_id txn_id {
                        ^ @ !v NurlDbErr { T 0 }
                    } {
                        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLockConflict } }
                    }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ( vec_push [LockEntry] . lt entries @ LockEntry { txn_id db_id ( bytes_clone key ) } )
    ^ @ !v NurlDbErr { T 0 }
}

@ lock_release_txn LockTable lt i txn_id → v {
    ? ! ( fault_should_fail ( fault_lock_cleanup ) ) {
        : ~ i k 0
        ~ < k ( vec_len [LockEntry] . lt entries ) {
            : ?LockEntry got ( vec_get [LockEntry] . lt entries k )
            ?? got {
                T e → {
                    ? == . e txn_id txn_id {
                        : ?LockEntry removed ( vec_remove [LockEntry] . lt entries k )
                        ?? removed { T r → ( __lock_entry_free r ) F _ → {} }
                    } {
                        = k + k 1
                    }
                }
                F _ → = k + k 1
            }
        }
    } {}
}

@ lock_count LockTable lt → i {
    ^ ( vec_len [LockEntry] . lt entries )
}
