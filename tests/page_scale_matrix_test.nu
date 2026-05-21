$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`

@ cleanup_scale_matrix_dir s dir → v {
    : ~ i k 0
    ~ < k 256 {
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

@ scale_matrix_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_ops ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ scale_matrix_key i n → String {
    : String key ( string_from `sk` )
    ( string_push_int key n )
    ^ key
}

@ scale_matrix_value s prefix i n → String {
    : String value ( string_from prefix )
    ( string_push_int value n )
    : ~ i k ( string_len value )
    ~ < k 48 {
        ( string_push_str value `x` )
        = k + k 1
    }
    ^ value
}

@ scale_matrix_put_loop Database db i count s prefix → !v NurlDbErr {
    : ~ i k 0
    ~ < k count {
        : String key ( scale_matrix_key k )
        : String value ( scale_matrix_value prefix k )
        : !v NurlDbErr put_r ( database_put_str db ( string_data key ) ( string_data value ) )
        ( string_free key )
        ( string_free value )
        ?? put_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
        = k + k 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ scale_matrix_get_loop Database db i count s prefix → b {
    : ~ b ok T
    : ~ i k 0
    ~ < k count {
        : String key ( scale_matrix_key k )
        : String want ( scale_matrix_value prefix k )
        : ?String got ( database_get_str db ( string_data key ) )
        ( string_free key )
        ?? got {
            T value → {
                ? != ( nurl_str_eq ( string_data value ) ( string_data want ) ) 1 { = ok F } {}
                ( string_free value )
            }
            F empty → { ( string_free empty ) = ok F }
        }
        ( string_free want )
        = k + k 1
    }
    ^ ok
}

@ scale_matrix_delete_stride Database db i count i stride → !i NurlDbErr {
    : ~ i removed 0
    : ~ i k 0
    ~ < k count {
        ? == % k stride 0 {
            : String key ( scale_matrix_key k )
            : !b NurlDbErr del_r ( database_delete_str db ( string_data key ) )
            ( string_free key )
            ?? del_r {
                F e → ^ @ !i NurlDbErr { F e }
                T ok → ? ok { = removed + removed 1 } {}
            }
        } {}
        = k + k 1
    }
    ^ @ !i NurlDbErr { T removed }
}

@ scale_matrix_cursor_count Database db → i {
    : Cursor cur ( cursor_open db )
    : ~ i n 0
    : ~ b ok ( cursor_first cur )
    ~ ok {
        = n + n 1
        = ok ( cursor_next cur )
    }
    ( cursor_free cur )
    ^ n
}

@ scale_matrix_reopen_count s dir i want → b {
    : ~ b ok F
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
                    ? == ( database_count db ) want { = ok T } {}
                    ( database_free db )
                }
                F _ → {}
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    ( env_config_free cfg )
    ^ ok
}

@ main → i {
    : s dir `nurl_db_page_scale_matrix`
    : s backup `nurl_db_page_scale_matrix_backup`
    : s restored `nurl_db_page_scale_matrix_restored`
    ( cleanup_scale_matrix_dir dir )
    ( cleanup_scale_matrix_dir backup )
    ( cleanup_scale_matrix_dir restored )
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    : i count 160
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    = . cfg log_file_max 512
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr puts ( scale_matrix_put_loop db count `v` )
                    : ~ b put_ok F
                    ?? puts { T _ → { ? == ( database_count db ) count { = put_ok T } {} } F _ → {} }
                    ( nurl_print `scale-put ` ) ? put_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                    ? != ( scale_matrix_record ledger put_ok ) 0 { = exit_code 1 } {}

                    : b get_ok ( scale_matrix_get_loop db count `v` )
                    ( nurl_print `scale-point-get ` ) ? get_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                    ? != ( scale_matrix_record ledger get_ok ) 0 { = exit_code 2 } {}

                    : i scan_n ( scale_matrix_cursor_count db )
                    : b scan_ok == scan_n count
                    ( nurl_print `scale-scan count=` ) ( nurl_print ( nurl_str_int scan_n ) ) ( nurl_print `\n` )
                    ? != ( scale_matrix_record ledger scan_ok ) 0 { = exit_code 3 } {}

                    : !v NurlDbErr updates ( scale_matrix_put_loop db count `u` )
                    : ~ b update_ok F
                    ?? updates { T _ → { ? ( scale_matrix_get_loop db count `u` ) { = update_ok T } {} } F _ → {} }
                    ( nurl_print `scale-update ` ) ? update_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                    ? != ( scale_matrix_record ledger update_ok ) 0 { = exit_code 4 } {}

                    : !i NurlDbErr del_r ( scale_matrix_delete_stride db count 3 )
                    : ~ b delete_ok F
                    ?? del_r {
                        T removed → {
                            : i remaining - count removed
                            ? == ( database_count db ) remaining { = delete_ok T } {}
                        }
                        F _ → {}
                    }
                    ( nurl_print `scale-delete ` ) ? delete_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                    ? != ( scale_matrix_record ledger delete_ok ) 0 { = exit_code 5 } {}

                    ( database_free db )
                }
                F _ → = exit_code 6
            }
            : !i NurlDbErr cp ( env_checkpoint env )
            : ~ b cp_ok F
            ?? cp { T _ → = cp_ok T F _ → {} }
            ? != ( scale_matrix_record ledger cp_ok ) 0 { = exit_code 7 } {}
            : !CleanerStats NurlDbErr clean_r ( env_clean env )
            : ~ b clean_ok F
            ?? clean_r { T _ → = clean_ok T F _ → {} }
            ? != ( scale_matrix_record ledger clean_ok ) 0 { = exit_code 8 } {}
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → = exit_code 9 }
        }
        F _ → = exit_code 10
    }
    ( env_config_free cfg )

    : !VerifyReport NurlDbErr verify_r ( verify_home dir )
    : ~ b verify_ok F
    ?? verify_r { T report → { ? > . report key_count 0 { = verify_ok T } {} } F _ → {} }
    ? != ( scale_matrix_record ledger verify_ok ) 0 { = exit_code 11 } {}

    : !BackupStats NurlDbErr backup_r ( backup_home dir backup )
    : ~ b backup_ok F
    ?? backup_r { T stats → { ? . stats verified { = backup_ok T } {} } F _ → {} }
    ? != ( scale_matrix_record ledger backup_ok ) 0 { = exit_code 12 } {}

    : !BackupStats NurlDbErr restore_r ( restore_home backup restored )
    : ~ b restore_ok F
    ?? restore_r { T stats → { ? . stats verified { = restore_ok T } {} } F _ → {} }
    : i deleted_expected / + count 2 3
    : i expected_remaining - count deleted_expected
    ? restore_ok { ? ( scale_matrix_reopen_count restored expected_remaining ) {} { = restore_ok F } } {}
    ? != ( scale_matrix_record ledger restore_ok ) 0 { = exit_code 13 } {}

    : b reopen_ok ( scale_matrix_reopen_count dir expected_remaining )
    ? != ( scale_matrix_record ledger reopen_ok ) 0 { = exit_code 14 } {}

    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 15 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_scale_matrix_dir restored )
    ( cleanup_scale_matrix_dir backup )
    ( cleanup_scale_matrix_dir dir )
    ^ exit_code
}
