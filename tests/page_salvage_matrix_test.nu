$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/fs.nu`

@ cleanup_salvage_matrix_dir s dir → v {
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

@ salvage_matrix_record PageCaseLedger ledger i category b ok → i {
    ( page_case_ledger_record ledger category ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ salvage_matrix_seed s dir → !v NurlDbErr {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } }
                T db → {
                    : !v NurlDbErr p1 ( database_put_str db `survivor` `wal-value` )
                    : !v NurlDbErr p2 ( database_put_str db `other` `still-here` )
                    ( database_free db )
                    ?? p1 { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
                    ?? p2 { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
                }
            }
            : !i NurlDbErr cp ( env_checkpoint env )
            ?? cp { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
            : !v NurlDbErr closed ( env_close env )
            ( env_config_free cfg )
            ^ closed
        }
    }
}

@ salvage_matrix_has_entry ( Vec PageCatalogKv ) entries s key_s s value_s → b {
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

@ main → i {
    : s dir `nurl_db_page_salvage_matrix`
    ( cleanup_salvage_matrix_dir dir )
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    : !v NurlDbErr seed ( salvage_matrix_seed dir )
    ?? seed { F _ → = exit_code 1 T _ → {} }

    : String page_path ( page_file_path dir )
    : !v IoErr rm_page ( file_delete ( string_data page_path ) )
    ( string_free page_path )
    ?? rm_page { F _ → = exit_code 2 T _ → {} }

    : !VerifyReport NurlDbErr verify_r ( verify_home dir )
    : ~ b verify_failed F
    ?? verify_r { T _ → {} F _ → = verify_failed T }
    ( nurl_print `salvage-verify-detects-missing-page ` ) ? verify_failed { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( salvage_matrix_record ledger ( page_test_category_corruption ) verify_failed ) 0 { = exit_code 3 } {}

    : !DbStats NurlDbErr stats_r ( stats_home dir )
    : ~ b stats_failed F
    ?? stats_r { T _ → {} F _ → = stats_failed T }
    ( nurl_print `salvage-stats-detects-missing-page ` ) ? stats_failed { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( salvage_matrix_record ledger ( page_test_category_corruption ) stats_failed ) 0 { = exit_code 4 } {}

    : !( Vec PageCatalogKv ) NurlDbErr salvage_r ( salvage_home dir )
    : ~ b salvage_ok F
    ?? salvage_r {
        T entries → {
            ? ( salvage_matrix_has_entry entries `survivor` `wal-value` ) { = salvage_ok T } {}
            ( salvage_entries_free entries )
        }
        F _ → {}
    }
    ( nurl_print `salvage-readonly-export ` ) ? salvage_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( salvage_matrix_record ledger ( page_test_category_ops ) salvage_ok ) 0 { = exit_code 5 } {}

    : b page_still_missing F
    : String page_path2 ( page_file_path dir )
    ? ! ( file_exists ( string_data page_path2 ) ) { = page_still_missing T } {}
    ( string_free page_path2 )
    ( nurl_print `salvage-source-unmodified ` ) ? page_still_missing { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( salvage_matrix_record ledger ( page_test_category_ops ) page_still_missing ) 0 { = exit_code 6 } {}

    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 7 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_salvage_matrix_dir dir )
    ^ exit_code
}
