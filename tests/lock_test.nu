$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ print_lock_result s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : LockTable locks ( lock_table_new )
    : ( Vec u ) key ( bytes_from_str `key` )
    : ( Vec u ) other ( bytes_from_str `other` )

    : !v NurlDbErr a1 ( lock_acquire locks 1 7 key )
    ( print_lock_result `tx1-key` a1 )
    : !v NurlDbErr a2 ( lock_acquire locks 1 7 key )
    ( print_lock_result `tx1-key-again` a2 )
    : !v NurlDbErr a3 ( lock_acquire locks 2 7 key )
    ( print_lock_result `tx2-key` a3 )
    : !v NurlDbErr a4 ( lock_acquire locks 2 7 other )
    ( print_lock_result `tx2-other` a4 )
    ( nurl_print `count ` )
    ( nurl_print ( nurl_str_int ( lock_count locks ) ) )
    ( nurl_print `\n` )
    ( lock_release_txn locks 1 )
    ( nurl_print `after-release-tx1 ` )
    ( nurl_print ( nurl_str_int ( lock_count locks ) ) )
    ( nurl_print `\n` )
    : !v NurlDbErr a5 ( lock_acquire locks 2 7 key )
    ( print_lock_result `tx2-key-after-release` a5 )
    ( nurl_print `final-count ` )
    ( nurl_print ( nurl_str_int ( lock_count locks ) ) )
    ( nurl_print `\n` )

    ( vec_free [u] key )
    ( vec_free [u] other )
    ( lock_table_free locks )
    ^ 0
}
