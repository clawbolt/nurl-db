$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_txn_append_failure_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ print_result s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_txn_append_failure_test`
    ( cleanup_txn_append_failure_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }
    : ( Vec u ) key ( bytes_from_str `fail-key` )
    : ( Vec u ) value ( bytes_from_str `fail-value` )
    : ~ i exit_code 0

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        F e → {
                            ( nurl_print `tx begin err ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 3
                        }
                        T tx → {
                            : *EnvState st # *EnvState . env ctl
                            : *LogState lst # *LogState . . st log ctl
                            : !v IoErr close_log ( durable_file_close . lst file )
                            ?? close_log { T _ → {} F _ → {} }
                            = . lst file @ DurableFile { # s 0 }

                            : !v NurlDbErr failed_put ( transaction_put tx db key value )
                            ( print_result `failed-put` failed_put )
                            : i locks_after ( lock_count . st locks )
                            ( nurl_print `locks-after-failure ` )
                            ( nurl_print ( nurl_str_int locks_after ) )
                            ( nurl_print `\n` )
                            ? != locks_after 0 { = exit_code 10 } {}

                            : *TransactionState txs # *TransactionState . tx ctl
                            ( nurl_print `tx-active-after-failure ` )
                            ( nurl_print ? . txs active `T` `F` )
                            ( nurl_print `\n` )
                            ? . txs active { = exit_code 11 } {}

                            : !i NurlDbErr cp_r ( env_checkpoint env )
                            ?? cp_r {
                                T _ → {
                                    ( nurl_print `checkpoint-after-failure unexpected ok\n` )
                                    = exit_code 12
                                }
                                F e → {
                                    ( nurl_print `checkpoint-after-failure ` )
                                    ( nurl_print ( ndb_err_msg e ) )
                                    ( nurl_print `\n` )
                                    ?? e {
                                        DbIo → {}
                                        _ → = exit_code 13
                                    }
                                }
                            }
                            ( transaction_free tx )
                        }
                    }
                    ( database_free db )
                }
            }
        }
    }

    ( vec_free [u] key )
    ( vec_free [u] value )
    ( env_config_free cfg )
    ( cleanup_txn_append_failure_dir dir )
    ^ exit_code
}
