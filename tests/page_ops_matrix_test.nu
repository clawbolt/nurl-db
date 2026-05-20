$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/fs.nu`

@ cleanup_ops_matrix_dir s dir → v {
    : ~ i k 0
    ~ < k 128 {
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

@ ops_matrix_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_ops ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ ops_matrix_has_entry ( Vec PageCatalogKv ) entries s key_s s value_s → b {
    : ~ b found F
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogKv] entries ) {
        : ?PageCatalogKv got ( vec_get [PageCatalogKv] entries k )
        ?? got {
            T kv → {
                : String key ( bytes_to_str . kv key )
                : String value ( bytes_to_str . kv value )
                ? & == ( nurl_str_eq ( string_data key ) key_s ) 1 == ( nurl_str_eq ( string_data value ) value_s ) 1 { = found T } {}
                ( string_free key )
                ( string_free value )
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ found
}

@ ops_matrix_get_restored s dir → b {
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
                    : ?String got ( database_get_str db `ops-key` )
                    ?? got {
                        T value → {
                            ? == ( nurl_str_eq ( string_data value ) `ops-value` ) 1 { = ok T } {}
                            ( string_free value )
                        }
                        F empty → ( string_free empty )
                    }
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
    : s dir `nurl_db_page_ops_matrix`
    : s backup `nurl_db_page_ops_matrix_backup`
    : s restored `nurl_db_page_ops_matrix_restored`
    ( cleanup_ops_matrix_dir dir )
    ( cleanup_ops_matrix_dir backup )
    ( cleanup_ops_matrix_dir restored )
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
                    : !v NurlDbErr p1 ( database_put_str db `ops-key` `ops-value` )
                    : !v NurlDbErr p2 ( database_put_str db `ops-extra` `extra` )
                    ?? p1 { F _ → = exit_code 1 T _ → {} }
                    ?? p2 { F _ → = exit_code 2 T _ → {} }
                    : !DbStats NurlDbErr live_stats ( env_stats env )
                    : ~ b live_ok F
                    ?? live_stats { T stats → { ? == . stats key_count 2 { = live_ok T } {} } F _ → {} }
                    ( nurl_print `ops-live-stats ` ) ? live_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                    ? != ( ops_matrix_record ledger live_ok ) 0 { = exit_code 3 } {}
                    : !VerifyReport NurlDbErr live_verify ( env_verify env )
                    : ~ b verify_ok F
                    ?? live_verify { T report → { ? == . report key_count 2 { = verify_ok T } {} } F _ → {} }
                    ( nurl_print `ops-live-verify ` ) ? verify_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                    ? != ( ops_matrix_record ledger verify_ok ) 0 { = exit_code 4 } {}
                    ( database_free db )
                }
                F _ → = exit_code 5
            }
            : !i NurlDbErr cp ( env_checkpoint env )
            : ~ b cp_ok F
            ?? cp { T _ → = cp_ok T F _ → {} }
            ? != ( ops_matrix_record ledger cp_ok ) 0 { = exit_code 6 } {}
            : !v NurlDbErr closed ( env_close env )
            ?? closed { F _ → = exit_code 7 T _ → {} }
        }
        F _ → = exit_code 8
    }
    ( env_config_free cfg )

    : !VerifyReport NurlDbErr home_verify ( verify_home dir )
    : ~ b home_verify_ok F
    ?? home_verify { T report → { ? == . report key_count 2 { = home_verify_ok T } {} } F _ → {} }
    ( nurl_print `ops-home-verify ` ) ? home_verify_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( ops_matrix_record ledger home_verify_ok ) 0 { = exit_code 9 } {}

    : !DbStats NurlDbErr home_stats ( stats_home dir )
    : ~ b home_stats_ok F
    ?? home_stats { T stats → { ? == . stats key_count 2 { = home_stats_ok T } {} } F _ → {} }
    ( nurl_print `ops-home-stats ` ) ? home_stats_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( ops_matrix_record ledger home_stats_ok ) 0 { = exit_code 10 } {}

    : !BackupStats NurlDbErr backup_r ( backup_home dir backup )
    : ~ b backup_ok F
    ?? backup_r { T stats → { ? . stats verified { = backup_ok T } {} } F _ → {} }
    ( nurl_print `ops-backup ` ) ? backup_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( ops_matrix_record ledger backup_ok ) 0 { = exit_code 11 } {}

    : !BackupStats NurlDbErr restore_r ( restore_home backup restored )
    : ~ b restore_ok F
    ?? restore_r { T stats → { ? . stats verified { = restore_ok T } {} } F _ → {} }
    ? restore_ok { ? ( ops_matrix_get_restored restored ) {} { = restore_ok F } } {}
    ( nurl_print `ops-restore ` ) ? restore_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( ops_matrix_record ledger restore_ok ) 0 { = exit_code 12 } {}

    : !( Vec PageCatalogKv ) NurlDbErr salvage_r ( salvage_home dir )
    : ~ b salvage_ok F
    ?? salvage_r {
        T entries → {
            ? ( ops_matrix_has_entry entries `ops-key` `ops-value` ) { = salvage_ok T } {}
            ( salvage_entries_free entries )
        }
        F _ → {}
    }
    ( nurl_print `ops-salvage ` ) ? salvage_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( ops_matrix_record ledger salvage_ok ) 0 { = exit_code 13 } {}

    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 14 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_ops_matrix_dir restored )
    ( cleanup_ops_matrix_dir backup )
    ( cleanup_ops_matrix_dir dir )
    ^ exit_code
}
