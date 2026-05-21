$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_cursor_matrix_dir s dir → v {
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

@ cursor_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_deterministic ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ cursor_expect_bool PageCaseLedger ledger b got b want s label → i {
    : ~ b ok F
    ? got { ? want { = ok T } {} } { ? want {} { = ok T } }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `mismatch` ) } ( nurl_print `\n` )
    ^ ( cursor_record ledger ok )
}

@ cursor_expect_at PageCaseLedger ledger Cursor cur s key s value s label → i {
    : ?( Vec u ) key_r ( cursor_key cur )
    : ?( Vec u ) value_r ( cursor_value cur )
    : ~ b ok F
    ?? key_r {
        T key_bytes → {
            : String ks ( bytes_to_str key_bytes )
            ?? value_r {
                T value_bytes → {
                    : String vs ( bytes_to_str value_bytes )
                    ? == ( nurl_str_eq ( string_data ks ) key ) 1 {
                        ? == ( nurl_str_eq ( string_data vs ) value ) 1 { = ok T } {}
                    } {}
                    ( string_free vs )
                    ( vec_free [u] value_bytes )
                }
                F value_bytes → ( vec_free [u] value_bytes )
            }
            ( string_free ks )
            ( vec_free [u] key_bytes )
        }
        F key_bytes → {
            ( vec_free [u] key_bytes )
            ?? value_r { T vb → ( vec_free [u] vb ) F vb → ( vec_free [u] vb ) }
        }
    }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `mismatch` ) } ( nurl_print `\n` )
    ^ ( cursor_record ledger ok )
}

@ main → i {
    : s dir `nurl_db_page_cursor_matrix_test`
    ( cleanup_cursor_matrix_dir dir )
    : ~ i exit_code 0
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 }
                T db → {
                    : Cursor empty ( cursor_open db )
                    ? != ( cursor_expect_bool ledger ( cursor_first empty ) F `empty-first` ) 0 { = exit_code 3 } {}
                    ( cursor_free empty )
                    : !v NurlDbErr pa ( database_put_str db `a` `1` )
                    : !v NurlDbErr pb ( database_put_str db `b` `2` )
                    : !v NurlDbErr pc ( database_put_str db `c` `3` )
                    ?? pa { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F _ → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) = exit_code 4 } }
                    ?? pb { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F _ → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) = exit_code 5 } }
                    ?? pc { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F _ → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) = exit_code 6 } }
                    : Cursor cur ( cursor_open db )
                    ? != ( cursor_expect_bool ledger ( cursor_first cur ) T `first` ) 0 { = exit_code 7 } {}
                    ? != ( cursor_expect_at ledger cur `a` `1` `at-a` ) 0 { = exit_code 8 } {}
                    ? != ( cursor_expect_bool ledger ( cursor_next cur ) T `next` ) 0 { = exit_code 9 } {}
                    ? != ( cursor_expect_at ledger cur `b` `2` `at-b` ) 0 { = exit_code 10 } {}
                    ? != ( cursor_expect_bool ledger ( cursor_prev cur ) T `prev` ) 0 { = exit_code 11 } {}
                    ? != ( cursor_expect_at ledger cur `a` `1` `back-a` ) 0 { = exit_code 12 } {}
                    : ( Vec u ) seek_b ( bytes_from_str `b` )
                    ? != ( cursor_expect_bool ledger ( cursor_seek cur seek_b ) T `seek-b` ) 0 { = exit_code 13 } {}
                    ( vec_free [u] seek_b )
                    ? != ( cursor_expect_at ledger cur `b` `2` `seek-at-b` ) 0 { = exit_code 14 } {}
                    : ( Vec u ) seek_z ( bytes_from_str `z` )
                    ? != ( cursor_expect_bool ledger ( cursor_seek cur seek_z ) F `seek-z` ) 0 { = exit_code 15 } {}
                    ( vec_free [u] seek_z )
                    ( cursor_free cur )
                    : !i NurlDbErr cp ( env_checkpoint env )
                    ?? cp { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F _ → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) = exit_code 16 } }
                    ( database_free db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 17 } }
        }
    }
    ( env_config_free cfg )
    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 18 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_cursor_matrix_dir dir )
    ^ exit_code
}
