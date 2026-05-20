$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/fs.nu`

@ cleanup_api_matrix_dir s dir → v {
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

@ api_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_deterministic ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ api_expect_v PageCaseLedger ledger s label !v NurlDbErr r → i {
    : ~ b ok F
    ?? r {
        T _ → = ok T
        F e → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }
    ^ ( api_record ledger ok )
}

@ api_expect_get PageCaseLedger ledger Database db s key s expected s label → i {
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
    ^ ( api_record ledger ok )
}

@ api_expect_missing PageCaseLedger ledger Database db s key s label → i {
    : ?String got ( database_get_str db key )
    : ~ b ok F
    ?? got {
        T value → ( string_free value )
        F empty → { ( string_free empty ) = ok T }
    }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `present` ) } ( nurl_print `\n` )
    ^ ( api_record ledger ok )
}

@ api_expect_count PageCaseLedger ledger Database db i want s label → i {
    : i got ( database_count db )
    : ~ b ok F
    ? == got want { = ok T } {}
    ( nurl_print label ) ( nurl_print ` got=` ) ( nurl_print ( nurl_str_int got ) ) ( nurl_print ` want=` ) ( nurl_print ( nurl_str_int want ) ) ( nurl_print `\n` )
    ^ ( api_record ledger ok )
}

@ main → i {
    : s dir `nurl_db_page_api_matrix_test`
    ( cleanup_api_matrix_dir dir )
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
                T main_db → {
                    ?? aux_r {
                        F e → { ( nurl_print `aux-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 }
                        T aux_db → {
                            ? != ( api_expect_v ledger `put-a` ( database_put_str main_db `a` `one` ) ) 0 { = exit_code 4 } {}
                            ? != ( api_expect_get ledger main_db `a` `one` `get-a` ) 0 { = exit_code 5 } {}
                            ? != ( api_expect_v ledger `replace-a` ( database_put_str main_db `a` `two` ) ) 0 { = exit_code 6 } {}
                            ? != ( api_expect_get ledger main_db `a` `two` `get-a2` ) 0 { = exit_code 7 } {}
                            ? != ( api_expect_v ledger `put-aux-a` ( database_put_str aux_db `a` `aux` ) ) 0 { = exit_code 8 } {}
                            ? != ( api_expect_get ledger aux_db `a` `aux` `get-aux-a` ) 0 { = exit_code 9 } {}
                            : !b NurlDbErr del_a ( database_delete_str main_db `a` )
                            ?? del_a { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F e → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) ( nurl_print `delete-a ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 } }
                            ? != ( api_expect_missing ledger main_db `a` `main-a-missing` ) 0 { = exit_code 11 } {}
                            ? != ( api_expect_get ledger aux_db `a` `aux` `aux-a-still` ) 0 { = exit_code 12 } {}
                            ? != ( api_expect_v ledger `put-b` ( database_put_str main_db `b` `bee` ) ) 0 { = exit_code 13 } {}
                            ? != ( api_expect_v ledger `put-c` ( database_put_str main_db `c` `see` ) ) 0 { = exit_code 14 } {}
                            ? != ( api_expect_count ledger main_db 2 `main-count` ) 0 { = exit_code 15 } {}
                            : !i NurlDbErr cp ( env_checkpoint env )
                            ?? cp { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F e → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 16 } }
                            ( database_free aux_db )
                        }
                    }
                    ( database_free main_db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 17 } }
        }
    }
    ( env_config_free cfg )

    ? == exit_code 0 {
        : EnvConfig cfg2 ( env_config_default dir )
        = . cfg2 engine @ StorageEngine { PageV2 }
        = . cfg2 durability @ DurabilityPolicy { Sync }
        : !Environment NurlDbErr reopened ( env_open cfg2 )
        ?? reopened {
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r { T db2 → { ? != ( api_expect_count ledger db2 2 `reopen-main-count` ) 0 { = exit_code 18 } {} ( database_free db2 ) } F e → { ( nurl_print `reopen-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 19 } }
                : !v NurlDbErr close2 ( env_close env2 )
                ?? close2 { T _ → {} F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 20 } }
            }
            F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 21 }
        }
        ( env_config_free cfg2 )
    } {}

    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 22 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_api_matrix_dir dir )
    ^ exit_code
}
