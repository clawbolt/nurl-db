$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_txn_isolation_dir s dir → v {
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

@ print_iso_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ print_iso_db_get Database db s key s label → v {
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

@ print_iso_tx_get Transaction tx Database db s key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?String got ( transaction_get_str tx db key )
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

@ expect_iso_db Database db s key s expected i code → i {
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ? != ( nurl_str_eq ( string_data value ) expected ) 1 { ( string_free value ) ^ code } {}
            ( string_free value )
            ^ 0
        }
        F empty → {
            ( string_free empty )
            ^ code
        }
    }
    ^ code
}

@ expect_iso_db_none Database db s key i code → i {
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ( string_free value )
            ^ code
        }
        F empty → {
            ( string_free empty )
            ^ 0
        }
    }
    ^ code
}

@ expect_iso_tx Transaction tx Database db s key s expected i code → i {
    : ?String got ( transaction_get_str tx db key )
    ?? got {
        T value → {
            ? != ( nurl_str_eq ( string_data value ) expected ) 1 { ( string_free value ) ^ code } {}
            ( string_free value )
            ^ 0
        }
        F empty → {
            ( string_free empty )
            ^ code
        }
    }
    ^ code
}

@ expect_iso_tx_none Transaction tx Database db s key i code → i {
    : ?String got ( transaction_get_str tx db key )
    ?? got {
        T value → {
            ( string_free value )
            ^ code
        }
        F empty → {
            ( string_free empty )
            ^ 0
        }
    }
    ^ code
}

@ main → i {
    : s dir `nurl_db_page_txn_isolation_test`
    ( cleanup_page_txn_isolation_dir dir )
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
                    : !v NurlDbErr seed ( database_put_str db `k1` `v1` )
                    ( print_iso_v `seed-k1` seed )
                    ?? seed { F _ → = exit_code 3 T _ → {} }

                    : !Transaction NurlDbErr writer_r ( transaction_begin env )
                    : !Transaction NurlDbErr reader_r ( transaction_begin env )
                    ?? writer_r {
                        F e → {
                            ( nurl_print `writer ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 4
                        }
                        T writer → {
                            ?? reader_r {
                                F e → {
                                    ( nurl_print `reader ` )
                                    ( nurl_print ( ndb_err_msg e ) )
                                    ( nurl_print `\n` )
                                    = exit_code 5
                                }
                                T reader → {
                                    : !v NurlDbErr w1 ( transaction_put_str writer db `k1` `v2` )
                                    : !v NurlDbErr w2 ( transaction_put_str writer db `k2` `new` )
                                    ( print_iso_v `writer-put-k1` w1 )
                                    ( print_iso_v `writer-put-k2` w2 )
                                    ?? w1 { F _ → = exit_code 6 T _ → {} }
                                    ?? w2 { F _ → = exit_code 7 T _ → {} }

                                    ( print_iso_tx_get writer db `k1` `writer-read-k1` )
                                    ( print_iso_tx_get writer db `k2` `writer-read-k2` )
                                    : i chk_w1 ( expect_iso_tx writer db `k1` `v2` 8 )
                                    : i chk_w2 ( expect_iso_tx writer db `k2` `new` 9 )
                                    ? != chk_w1 0 { = exit_code chk_w1 } {}
                                    ? != chk_w2 0 { = exit_code chk_w2 } {}

                                    ( print_iso_db_get db `k1` `db-before-commit-k1` )
                                    ( print_iso_db_get db `k2` `db-before-commit-k2` )
                                    : i chk_db1 ( expect_iso_db db `k1` `v1` 10 )
                                    : i chk_db2 ( expect_iso_db_none db `k2` 11 )
                                    ? != chk_db1 0 { = exit_code chk_db1 } {}
                                    ? != chk_db2 0 { = exit_code chk_db2 } {}

                                    ( print_iso_tx_get reader db `k1` `reader-before-commit-k1` )
                                    ( print_iso_tx_get reader db `k2` `reader-before-commit-k2` )
                                    : i chk_r1 ( expect_iso_tx reader db `k1` `v1` 12 )
                                    : i chk_r2 ( expect_iso_tx_none reader db `k2` 13 )
                                    ? != chk_r1 0 { = exit_code chk_r1 } {}
                                    ? != chk_r2 0 { = exit_code chk_r2 } {}

                                    : !v NurlDbErr commit_writer ( transaction_commit writer )
                                    ( print_iso_v `writer-commit` commit_writer )
                                    ?? commit_writer { F _ → = exit_code 14 T _ → {} }

                                    ( print_iso_tx_get reader db `k1` `reader-after-commit-k1` )
                                    : i chk_r3 ( expect_iso_tx reader db `k1` `v2` 15 )
                                    ? != chk_r3 0 { = exit_code chk_r3 } {}
                                    : !v NurlDbErr abort_reader ( transaction_abort reader )
                                    ( print_iso_v `reader-abort` abort_reader )
                                    ?? abort_reader { F _ → = exit_code 16 T _ → {} }
                                    ( transaction_free reader )
                                }
                            }
                            ( transaction_free writer )
                        }
                    }

                    ( print_iso_db_get db `k1` `db-after-commit-k1` )
                    ( print_iso_db_get db `k2` `db-after-commit-k2` )
                    : i chk_final1 ( expect_iso_db db `k1` `v2` 17 )
                    : i chk_final2 ( expect_iso_db db `k2` `new` 18 )
                    ? != chk_final1 0 { = exit_code chk_final1 } {}
                    ? != chk_final2 0 { = exit_code chk_final2 } {}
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
                    ( print_iso_db_get db2 `k1` `reopen-k1` )
                    ( print_iso_db_get db2 `k2` `reopen-k2` )
                    : i chk_reopen1 ( expect_iso_db db2 `k1` `v2` 21 )
                    : i chk_reopen2 ( expect_iso_db db2 `k2` `new` 22 )
                    ? != chk_reopen1 0 { = exit_code chk_reopen1 } {}
                    ? != chk_reopen2 0 { = exit_code chk_reopen2 } {}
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
    ( cleanup_page_txn_isolation_dir dir )
    ^ exit_code
}
