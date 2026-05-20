$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`

@ cleanup_history_matrix_dir s dir → v {
    : ~ i k 0
    ~ < k 64 {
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

@ history_key i idx → String {
    : String key ( string_from `h` )
    ( string_push_int key idx )
    ^ key
}

@ history_value i idx → String {
    : String value ( string_from `v` )
    ( string_push_int value idx )
    ^ value
}

@ history_cursor_count Database db → i {
    : Cursor cur ( cursor_open db )
    : ~ i count 0
    : ~ b ok ( cursor_first cur )
    ~ ok {
        = count + count 1
        = ok ( cursor_next cur )
    }
    ( cursor_free cur )
    ^ count
}

@ history_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_logical ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ history_put_num PageCaseLedger ledger Database db i key_num i value_num s label → i {
    : String key ( history_key key_num )
    : String value ( history_value value_num )
    : !v NurlDbErr put_r ( database_put_str db ( string_data key ) ( string_data value ) )
    : ~ b ok F
    ?? put_r {
        T _ → = ok T
        F e → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }
    ( string_free key )
    ( string_free value )
    ^ ( history_record ledger ok )
}

@ history_delete_num PageCaseLedger ledger Database db i key_num s label → i {
    : String key ( history_key key_num )
    : !b NurlDbErr del_r ( database_delete_str db ( string_data key ) )
    : ~ b ok F
    ?? del_r {
        T _ → = ok T
        F e → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }
    ( string_free key )
    ^ ( history_record ledger ok )
}

@ history_expect_num PageCaseLedger ledger Database db i key_num i value_num s label → i {
    : String key ( history_key key_num )
    : String want ( history_value value_num )
    : ?String got ( database_get_str db ( string_data key ) )
    : ~ b ok F
    ?? got {
        T value → {
            ? == ( nurl_str_eq ( string_data value ) ( string_data want ) ) 1 { = ok T } {}
            ( string_free value )
        }
        F empty → ( string_free empty )
    }
    ( nurl_print label )
    ( nurl_print ` ` )
    ? ok { ( nurl_print `ok` ) } { ( nurl_print `mismatch` ) }
    ( nurl_print `\n` )
    ( string_free key )
    ( string_free want )
    ^ ( history_record ledger ok )
}

@ history_expect_missing PageCaseLedger ledger Database db i key_num s label → i {
    : String key ( history_key key_num )
    : ?String got ( database_get_str db ( string_data key ) )
    : ~ b ok F
    ?? got {
        T value → ( string_free value )
        F empty → { ( string_free empty ) = ok T }
    }
    ( nurl_print label )
    ( nurl_print ` ` )
    ? ok { ( nurl_print `ok` ) } { ( nurl_print `present` ) }
    ( nurl_print `\n` )
    ( string_free key )
    ^ ( history_record ledger ok )
}

@ history_expect_count PageCaseLedger ledger Database db i want s label → i {
    : i count ( database_count db )
    : i cursor_count ( history_cursor_count db )
    : ~ b ok F
    ? == count want {
        ? == cursor_count want { = ok T } {}
    } {}
    ( nurl_print label )
    ( nurl_print ` count=` )
    ( nurl_print ( nurl_str_int count ) )
    ( nurl_print ` cursor=` )
    ( nurl_print ( nurl_str_int cursor_count ) )
    ( nurl_print ` want=` )
    ( nurl_print ( nurl_str_int want ) )
    ( nurl_print `\n` )
    ^ ( history_record ledger ok )
}

@ history_tx_put PageCaseLedger ledger Environment env Database db i key_num i value_num b commit_it s label → i {
    : !Transaction NurlDbErr tx_r ( transaction_begin env )
    ?? tx_r {
        F e → {
            ( nurl_print label ) ( nurl_print ` begin ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` )
            ^ ( history_record ledger F )
        }
        T tx → {
            : String key ( history_key key_num )
            : String value ( history_value value_num )
            : !v NurlDbErr put_r ( transaction_put_str tx db ( string_data key ) ( string_data value ) )
            ( string_free key )
            ( string_free value )
            : ~ b ok F
            ?? put_r {
                F e → { ( nurl_print label ) ( nurl_print ` put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                T _ → {
                    ? commit_it {
                        : !v NurlDbErr commit_r ( transaction_commit tx )
                        ?? commit_r { T _ → = ok T F e → { ( nurl_print label ) ( nurl_print ` commit ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    } {
                        : !v NurlDbErr abort_r ( transaction_abort tx )
                        ?? abort_r { T _ → = ok T F e → { ( nurl_print label ) ( nurl_print ` abort ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    }
                }
            }
            ( transaction_free tx )
            ^ ( history_record ledger ok )
        }
    }
}

@ main → i {
    : s dir `nurl_db_page_history_matrix_test`
    ( cleanup_history_matrix_dir dir )
    : ~ i exit_code 0
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg log_file_max 256

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T env → {
            : !Database NurlDbErr asc_r ( env_open_database env `asc` )
            ?? asc_r {
                T asc → {
                    : ~ i k 0
                    ~ < k 8 {
                        ? != ( history_put_num ledger asc k k `asc-put` ) 0 { = exit_code 2 } {}
                        = k + k 1
                    }
                    ? != ( history_expect_count ledger asc 8 `asc-count` ) 0 { = exit_code 3 } {}
                    ? != ( history_expect_num ledger asc 7 7 `asc-get-last` ) 0 { = exit_code 4 } {}
                    ( database_free asc )
                }
                F e → { ( nurl_print `asc-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 }
            }

            : !Database NurlDbErr desc_r ( env_open_database env `desc` )
            ?? desc_r {
                T desc → {
                    : ~ i d 7
                    ~ >= d 0 {
                        ? != ( history_put_num ledger desc d + d 10 `desc-put` ) 0 { = exit_code 6 } {}
                        = d - d 1
                    }
                    ? != ( history_expect_count ledger desc 8 `desc-count` ) 0 { = exit_code 7 } {}
                    ? != ( history_expect_num ledger desc 0 10 `desc-get-first` ) 0 { = exit_code 8 } {}
                    ( database_free desc )
                }
                F e → { ( nurl_print `desc-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 9 }
            }

            : !Database NurlDbErr upd_r ( env_open_database env `updates` )
            ?? upd_r {
                T upd → {
                    ? != ( history_put_num ledger upd 1 1 `update-put` ) 0 { = exit_code 10 } {}
                    ? != ( history_put_num ledger upd 1 2 `update-replace` ) 0 { = exit_code 11 } {}
                    ? != ( history_put_num ledger upd 2 3 `update-put2` ) 0 { = exit_code 12 } {}
                    ? != ( history_delete_num ledger upd 2 `update-delete` ) 0 { = exit_code 13 } {}
                    ? != ( history_expect_num ledger upd 1 2 `update-get` ) 0 { = exit_code 14 } {}
                    ? != ( history_expect_missing ledger upd 2 `update-missing` ) 0 { = exit_code 15 } {}
                    ? != ( history_expect_count ledger upd 1 `update-count` ) 0 { = exit_code 16 } {}
                    ( database_free upd )
                }
                F e → { ( nurl_print `updates-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 17 }
            }

            : !Database NurlDbErr txdb_r ( env_open_database env `txhist` )
            ?? txdb_r {
                T txdb → {
                    ? != ( history_tx_put ledger env txdb 1 100 T `tx-commit` ) 0 { = exit_code 18 } {}
                    ? != ( history_tx_put ledger env txdb 2 200 F `tx-abort` ) 0 { = exit_code 19 } {}
                    ? != ( history_expect_num ledger txdb 1 100 `tx-committed` ) 0 { = exit_code 20 } {}
                    ? != ( history_expect_missing ledger txdb 2 `tx-aborted` ) 0 { = exit_code 21 } {}
                    ( database_free txdb )
                }
                F e → { ( nurl_print `txhist-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 22 }
            }

            : !i NurlDbErr cp ( env_checkpoint env )
            ?? cp {
                T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T )
                F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 23 }
            }
            : !CleanerStats NurlDbErr clean_r ( env_clean env )
            ?? clean_r {
                T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T )
                F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `clean ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 24 }
            }

            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 25 } }
        }
    }
    ( env_config_free cfg )

    ? == exit_code 0 {
        : EnvConfig cfg2 ( env_config_default dir )
        = . cfg2 engine @ StorageEngine { PageV2 }
        = . cfg2 durability @ DurabilityPolicy { Sync }
        = . cfg2 log_file_max 256
        : !Environment NurlDbErr reopened ( env_open cfg2 )
        ?? reopened {
            F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 26 }
            T env2 → {
                : !Database NurlDbErr asc2_r ( env_open_database env2 `asc` )
                ?? asc2_r {
                    T asc2 → {
                        ? != ( history_expect_count ledger asc2 8 `reopen-asc-count` ) 0 { = exit_code 27 } {}
                        ? != ( history_expect_num ledger asc2 0 0 `reopen-asc-first` ) 0 { = exit_code 28 } {}
                        ( database_free asc2 )
                    }
                    F e → { ( nurl_print `reopen-asc ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 29 }
                }
                : !Database NurlDbErr upd2_r ( env_open_database env2 `updates` )
                ?? upd2_r {
                    T upd2 → {
                        ? != ( history_expect_count ledger upd2 1 `reopen-update-count` ) 0 { = exit_code 30 } {}
                        ? != ( history_expect_num ledger upd2 1 2 `reopen-update-get` ) 0 { = exit_code 31 } {}
                        ( database_free upd2 )
                    }
                    F e → { ( nurl_print `reopen-updates ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 32 }
                }
                : !v NurlDbErr close2 ( env_close env2 )
                ?? close2 { T _ → {} F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 33 } }
            }
        }
        ( env_config_free cfg2 )
    } {}

    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 34 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_history_matrix_dir dir )
    ^ exit_code
}
