// nurl-db/src/txn.nu — transaction handle and private write set.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/tree.nu`

: TxnWrite {
    i db_id
    i kind
    ( Vec u ) key
    ( Vec u ) value
}

: TransactionState {
    s env
    i id
    b active
    ( Vec TxnWrite ) writes
}

: Transaction { s ctl }

@ txn_write_put_kind → i { ^ 1 }
@ txn_write_delete_kind → i { ^ 2 }

@ txn_write_free TxnWrite w → v {
    ( vec_free [u] . w key )
    ( vec_free [u] . w value )
}

@ txn_write_find ( Vec TxnWrite ) writes i db_id ( Vec u ) key → ?i {
    : i n ( vec_len [TxnWrite] writes )
    : ~ i k 0
    ~ < k n {
        : ?TxnWrite got ( vec_get [TxnWrite] writes k )
        ?? got {
            T w → {
                ? & == . w db_id db_id ( bytes_eq . w key key ) {
                    ^ @ ?i { T k }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?i { F 0 }
}

@ txn_write_upsert_put ( Vec TxnWrite ) writes i db_id ( Vec u ) key ( Vec u ) value → v {
    : ?i existing ( txn_write_find writes db_id key )
    ?? existing {
        T idx → {
            : ?TxnWrite old ( vec_remove [TxnWrite] writes idx )
            ?? old { T w → ( txn_write_free w ) F _ → {} }
            : b _ ( vec_insert [TxnWrite] writes idx @ TxnWrite { db_id ( txn_write_put_kind ) ( bytes_clone key ) ( bytes_clone value ) } )
        }
        F _ → {
            ( vec_push [TxnWrite] writes @ TxnWrite { db_id ( txn_write_put_kind ) ( bytes_clone key ) ( bytes_clone value ) } )
        }
    }
}

@ txn_write_upsert_delete ( Vec TxnWrite ) writes i db_id ( Vec u ) key → v {
    : ?i existing ( txn_write_find writes db_id key )
    ?? existing {
        T idx → {
            : ?TxnWrite old ( vec_remove [TxnWrite] writes idx )
            ?? old { T w → ( txn_write_free w ) F _ → {} }
            : b _ ( vec_insert [TxnWrite] writes idx @ TxnWrite { db_id ( txn_write_delete_kind ) ( bytes_clone key ) ( vec_new [u] ) } )
        }
        F _ → {
            ( vec_push [TxnWrite] writes @ TxnWrite { db_id ( txn_write_delete_kind ) ( bytes_clone key ) ( vec_new [u] ) } )
        }
    }
}

@ txn_writes_clear ( Vec TxnWrite ) writes → v {
    ( vec_free_with [TxnWrite] writes \ TxnWrite w → v { ( txn_write_free w ) } )
}

@ txn_writes_reset ( Vec TxnWrite ) writes → v {
    ~ < 0 ( vec_len [TxnWrite] writes ) {
        : ?TxnWrite old ( vec_remove [TxnWrite] writes 0 )
        ?? old { T w → ( txn_write_free w ) F _ → {} }
    }
}

@ transaction_id Transaction tx → i {
    : *TransactionState st # *TransactionState . tx ctl
    ^ . st id
}

@ transaction_active Transaction tx → b {
    : *TransactionState st # *TransactionState . tx ctl
    ^ . st active
}
