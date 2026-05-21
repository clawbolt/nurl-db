$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/fs.nu`

@ cleanup_boundary_values_dir s dir → v {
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

@ boundary_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_ops ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ boundary_bytes i n u fill → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] n )
    : ~ i k 0
    ~ < k n {
        ( vec_push [u] out fill )
        = k + k 1
    }
    ^ out
}

@ boundary_expect_put PageCaseLedger ledger s label !v NurlDbErr r b want_ok → i {
    : ~ b ok F
    ?? r {
        T _ → ? want_ok { = ok T } {}
        F e → {
            ? ! want_ok {
                ?? e { DbProductionProfile → = ok T _ → {} }
            } {}
        }
    }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ^ ( boundary_record ledger ok )
}

@ boundary_expect_get_len PageCaseLedger ledger Database db ( Vec u ) key i want s label → i {
    : ~ b ok F
    : ?( Vec u ) got ( database_get db key )
    ?? got {
        T value → {
            ? == ( vec_len [u] value ) want { = ok T } {}
            ( vec_free [u] value )
        }
        F empty → ( vec_free [u] empty )
    }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ^ ( boundary_record ledger ok )
}

@ main → i {
    : s dir `nurl_db_page_boundary_values`
    ( cleanup_boundary_values_dir dir )
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : ( Vec u ) empty_key ( vec_new [u] )
                    : ( Vec u ) one_byte ( bytes_from_str `v` )
                    : !v NurlDbErr empty_put ( database_put db empty_key one_byte )
                    ? != ( boundary_expect_put ledger `boundary-empty-key` empty_put T ) 0 { = exit_code 1 } {}
                    ? != ( boundary_expect_get_len ledger db empty_key 1 `boundary-empty-key-get` ) 0 { = exit_code 2 } {}

                    : ( Vec u ) max_key ( boundary_bytes ( page_v2_limited_production_max_key_bytes ) # u 75 )
                    : ( Vec u ) max_value ( boundary_bytes ( page_v2_limited_production_max_value_bytes ) # u 86 )
                    : !v NurlDbErr max_put ( database_put db max_key max_value )
                    ? != ( boundary_expect_put ledger `boundary-max-key-value` max_put T ) 0 { = exit_code 3 } {}
                    ? != ( boundary_expect_get_len ledger db max_key ( page_v2_limited_production_max_value_bytes ) `boundary-max-value-get` ) 0 { = exit_code 4 } {}

                    : ( Vec u ) too_big_key ( boundary_bytes + ( page_v2_limited_production_max_key_bytes ) 1 # u 75 )
                    : !v NurlDbErr too_big_key_put ( database_put db too_big_key one_byte )
                    ? != ( boundary_expect_put ledger `boundary-too-big-key` too_big_key_put F ) 0 { = exit_code 5 } {}

                    : ( Vec u ) small_key ( bytes_from_str `too-big-value` )
                    : ( Vec u ) too_big_value ( boundary_bytes + ( page_v2_limited_production_max_value_bytes ) 1 # u 86 )
                    : !v NurlDbErr too_big_value_put ( database_put db small_key too_big_value )
                    ? != ( boundary_expect_put ledger `boundary-too-big-value` too_big_value_put F ) 0 { = exit_code 6 } {}

                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : ( Vec u ) tx_key ( bytes_from_str `tx-max` )
                            : !v NurlDbErr tx_put ( transaction_put tx db tx_key max_value )
                            ? != ( boundary_expect_put ledger `boundary-tx-max-value` tx_put T ) 0 { = exit_code 7 } {}
                            : !v NurlDbErr tx_commit ( transaction_commit tx )
                            ? != ( boundary_expect_put ledger `boundary-tx-commit` tx_commit T ) 0 { = exit_code 8 } {}
                            ( vec_free [u] tx_key )
                            ( transaction_free tx )
                        }
                        F _ → = exit_code 9
                    }

                    : !b NurlDbErr del_empty ( database_delete db empty_key )
                    : ~ b del_ok F
                    ?? del_empty { T ok → = del_ok ok F _ → {} }
                    ( nurl_print `boundary-delete-empty-key ` ) ? del_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                    ? != ( boundary_record ledger del_ok ) 0 { = exit_code 10 } {}

                    ( vec_free [u] too_big_value )
                    ( vec_free [u] small_key )
                    ( vec_free [u] too_big_key )
                    ( vec_free [u] max_value )
                    ( vec_free [u] max_key )
                    ( vec_free [u] one_byte )
                    ( vec_free [u] empty_key )
                    ( database_free db )
                }
                F _ → = exit_code 11
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → = exit_code 12 }
        }
        F _ → = exit_code 13
    }
    ( env_config_free cfg )

    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 14 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_boundary_values_dir dir )
    ^ exit_code
}
