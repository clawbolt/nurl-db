$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/fs.nu`

@ cleanup_txn_matrix_dir s dir → v {
    : ~ i k 0
    ~ < k 32 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) { : !v IoErr _ ( file_delete ( string_data p ) ) } {}
        ( string_free p )
        = k + k 1
    }
    : String page_path ( page_file_path dir )
    ? ( file_exists ( string_data page_path ) ) { : !v IoErr _ ( file_delete ( string_data page_path ) ) } {}
    ( string_free page_path )
    : String manifest ( manifest_file_path dir )
    ? ( file_exists ( string_data manifest ) ) { : !v IoErr _ ( file_delete ( string_data manifest ) ) } {}
    ( string_free manifest )
    : String lock_path ( env_owner_lock_path dir )
    ? ( file_exists ( string_data lock_path ) ) { : !v IoErr _ ( dir_remove ( string_data lock_path ) ) } {}
    ( string_free lock_path )
    ? ( file_exists dir ) { : !v IoErr _ ( dir_remove dir ) } {}
}

@ txn_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_deterministic ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ txn_expect_v PageCaseLedger ledger s label !v NurlDbErr r → i {
    : ~ b ok F
    ?? r { T _ → = ok T F e → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
    ^ ( txn_record ledger ok )
}

@ txn_expect_lock_conflict PageCaseLedger ledger s label !v NurlDbErr r → i {
    : ~ b ok F
    ?? r {
        T _ → {}
        F e → ?? e { DbLockConflict → = ok T _ → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
    }
    ^ ( txn_record ledger ok )
}

@ txn_expect_db PageCaseLedger ledger Database db s key s expected s label → i {
    : ?String got ( database_get_str db key )
    : ~ b ok F
    ?? got {
        T value → {
            ? == ( nurl_str_eq ( string_data value ) expected ) 1 { = ok T } {}
            ( string_free value )
        }
        F empty → ( string_free empty )
    }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `mismatch` ) } ( nurl_print `\n` )
    ^ ( txn_record ledger ok )
}

@ txn_expect_missing PageCaseLedger ledger Database db s key s label → i {
    : ?String got ( database_get_str db key )
    : ~ b ok F
    ?? got { T value → ( string_free value ) F empty → { ( string_free empty ) = ok T } }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `present` ) } ( nurl_print `\n` )
    ^ ( txn_record ledger ok )
}

@ txn_expect_tx PageCaseLedger ledger Transaction tx Database db s key s expected s label → i {
    : ?String got ( transaction_get_str tx db key )
    : ~ b ok F
    ?? got {
        T value → {
            ? == ( nurl_str_eq ( string_data value ) expected ) 1 { = ok T } {}
            ( string_free value )
        }
        F empty → ( string_free empty )
    }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `mismatch` ) } ( nurl_print `\n` )
    ^ ( txn_record ledger ok )
}

@ main → i {
    : s dir `nurl_db_page_txn_matrix_test`
    ( cleanup_txn_matrix_dir dir )
    : ~ i exit_code 0
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T env → {
            : !Database NurlDbErr main_r ( env_open_database env `main` )
            : !Database NurlDbErr aux_r ( env_open_database env `aux` )
            ?? main_r {
                F e → { ( nurl_print `main-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 }
                T db → {
                    ?? aux_r {
                        F e → { ( nurl_print `aux-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 }
                        T aux → {
                            ? != ( txn_expect_v ledger `seed` ( database_put_str db `k1` `v1` ) ) 0 { = exit_code 4 } {}
                            : !Transaction NurlDbErr tx1_r ( transaction_begin env )
                            ?? tx1_r {
                                F e → { ( nurl_print `tx1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 }
                                T tx1 → {
                                    ? != ( txn_expect_v ledger `tx1-put` ( transaction_put_str tx1 db `k1` `v2` ) ) 0 { = exit_code 6 } {}
                                    ? != ( txn_expect_tx ledger tx1 db `k1` `v2` `tx1-read-your-writes` ) 0 { = exit_code 7 } {}
                                    ? != ( txn_expect_db ledger db `k1` `v1` `db-before-commit` ) 0 { = exit_code 8 } {}
                                    : !Transaction NurlDbErr tx2_r ( transaction_begin env )
                                    ?? tx2_r {
                                        T tx2 → {
                                            ? != ( txn_expect_lock_conflict ledger `tx2-same-key` ( transaction_put_str tx2 db `k1` `blocked` ) ) 0 { = exit_code 9 } {}
                                            ? != ( txn_expect_v ledger `tx2-other-db` ( transaction_put_str tx2 aux `k1` `aux` ) ) 0 { = exit_code 10 } {}
                                            ? != ( txn_expect_v ledger `tx2-abort` ( transaction_abort tx2 ) ) 0 { = exit_code 11 } {}
                                            ( transaction_free tx2 )
                                        }
                                        F e → { ( nurl_print `tx2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 12 }
                                    }
                                    ? != ( txn_expect_v ledger `tx1-commit` ( transaction_commit tx1 ) ) 0 { = exit_code 13 } {}
                                    ( transaction_free tx1 )
                                }
                            }
                            ? != ( txn_expect_db ledger db `k1` `v2` `db-after-commit` ) 0 { = exit_code 14 } {}
                            ? != ( txn_expect_missing ledger aux `k1` `aux-aborted` ) 0 { = exit_code 15 } {}
                            : !Transaction NurlDbErr tx3_r ( transaction_begin env )
                            ?? tx3_r {
                                T tx3 → {
                                    ? != ( txn_expect_v ledger `tx3-put` ( transaction_put_str tx3 db `k2` `temp` ) ) 0 { = exit_code 16 } {}
                                    ? != ( txn_expect_v ledger `tx3-abort` ( transaction_abort tx3 ) ) 0 { = exit_code 17 } {}
                                    ( transaction_free tx3 )
                                }
                                F e → { ( nurl_print `tx3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 18 }
                            }
                            ? != ( txn_expect_missing ledger db `k2` `k2-after-abort` ) 0 { = exit_code 19 } {}
                            ( database_free aux )
                        }
                    }
                    ( database_free db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 20 } }
        }
    }
    ( env_config_free cfg )
    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 21 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_txn_matrix_dir dir )
    ^ exit_code
}
