$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_txn_sync_failure_dir s dir → v {
    : ~ i k 0
    ~ < k 16 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    : String page_path ( page_file_path dir )
    ? ( file_exists ( string_data page_path ) ) {
        : !v IoErr _ ( file_delete ( string_data page_path ) )
    } {}
    ( string_free page_path )
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ print_sync_failure_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ print_sync_failure_get Database db s key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ( nurl_print ( string_data value ) )
            ( string_free value )
        }
        F empty → {
            ( string_free empty )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_txn_sync_failure_test`
    ( cleanup_page_txn_sync_failure_dir dir )
    ( fault_reset )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : ~ i exit_code 0

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        F e → {
                            ( nurl_print `tx ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 3
                        }
                        T tx → {
                            : !v NurlDbErr put_r ( transaction_put_str tx db `sync-key` `ambiguous` )
                            ( print_sync_failure_v `put-before-sync-fault` put_r )
                            ( fault_fail_next ( fault_wal_sync ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            ( print_sync_failure_v `commit-sync-fault` commit_r )
                            ?? commit_r {
                                T _ → = exit_code 10
                                F e → ?? e { DbDurabilityAmbiguous → {} _ → = exit_code 11 }
                            }

                            : *EnvState st # *EnvState . env ctl
                            : i locks_after ( lock_count . st locks )
                            ( nurl_print `locks-after-sync-fault ` )
                            ( nurl_print ( nurl_str_int locks_after ) )
                            ( nurl_print `\n` )
                            ? != locks_after 0 { = exit_code 12 } {}

                            ( nurl_print `tx-active-after-sync-fault ` )
                            ( nurl_print ? ( transaction_active tx ) `T` `F` )
                            ( nurl_print `\n` )
                            ? ( transaction_active tx ) { = exit_code 13 } {}

                            ( print_sync_failure_get db `sync-key` `visible-after-sync-fault` )
                            : ?String visible ( database_get_str db `sync-key` )
                            ?? visible {
                                T value → {
                                    ? != ( nurl_str_eq ( string_data value ) `ambiguous` ) 1 { = exit_code 14 } {}
                                    ( string_free value )
                                }
                                F empty → { ( string_free empty ) = exit_code 15 }
                            }

                            : !v NurlDbErr closed_put ( transaction_put_str tx db `sync-key` `again` )
                            ( print_sync_failure_v `put-after-sync-fault` closed_put )
                            ?? closed_put {
                                T _ → = exit_code 16
                                F e → ?? e { DbTxnClosed → {} _ → = exit_code 17 }
                            }
                            ( transaction_free tx )
                        }
                    }
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 20 } {} } }
        }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_sync_failure_get db2 `sync-key` `reopen-after-sync-fault` )
                    : ?String reopened_value ( database_get_str db2 `sync-key` )
                    ?? reopened_value {
                        T value → {
                            ? != ( nurl_str_eq ( string_data value ) `ambiguous` ) 1 { = exit_code 21 } {}
                            ( string_free value )
                        }
                        F empty → { ( string_free empty ) = exit_code 22 }
                    }
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 23 } {} }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 24 } {} } }
        }
        F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 25 } {} }
    }

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_page_txn_sync_failure_dir dir )
    ^ exit_code
}
