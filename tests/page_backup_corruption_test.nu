$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/fs.nu`

@ cleanup_backup_corruption_dir s dir → v {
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

@ backup_corruption_record PageCaseLedger ledger i category b ok → i {
    ( page_case_ledger_record ledger category ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ backup_corruption_err_code NurlDbErr e → i {
    ^ ?? e {
        DbBackupRequiresClosed → 1
        DbBackupTargetExists → 2
        DbManifestMismatch → 3
        DbIo → 4
        _ → 99
    }
}

@ backup_corruption_seed s dir PageCaseLedger ledger → i {
    : ~ i failures 0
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
                    : !v NurlDbErr put_r ( database_put_str db `backup-key` `backup-value` )
                    ?? put_r { F _ → = failures + failures 1 T _ → {} }
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !BackupStats NurlDbErr open_backup ( backup_home dir `nurl_db_page_backup_corruption_open_target` )
            : ~ b open_reject F
            ?? open_backup { T _ → {} F e → { ? == ( backup_corruption_err_code e ) 1 { = open_reject T } {} } }
            ( nurl_print `backup-open-source-reject ` ) ? open_reject { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
            ? != ( backup_corruption_record ledger ( page_test_category_ops ) open_reject ) 0 { = failures + failures 1 } {}
            : !i NurlDbErr cp ( env_checkpoint env )
            ?? cp { F _ → = failures + failures 1 T _ → {} }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )
    ( cleanup_backup_corruption_dir `nurl_db_page_backup_corruption_open_target` )
    ^ failures
}

@ backup_corruption_source_ok s dir → b {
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
                    : ?String got ( database_get_str db `backup-key` )
                    ?? got {
                        T value → {
                            ? == ( nurl_str_eq ( string_data value ) `backup-value` ) 1 { = ok T } {}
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
    : s source `nurl_db_page_backup_corruption_source`
    : s backup `nurl_db_page_backup_corruption_copy`
    : s restored `nurl_db_page_backup_corruption_restored`
    : s existing `nurl_db_page_backup_corruption_existing`
    ( cleanup_backup_corruption_dir source )
    ( cleanup_backup_corruption_dir backup )
    ( cleanup_backup_corruption_dir restored )
    ( cleanup_backup_corruption_dir existing )
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    ? != ( backup_corruption_seed source ledger ) 0 { = exit_code 1 } {}

    : !BackupStats NurlDbErr backup_r ( backup_home source backup )
    : ~ b backup_ok F
    ?? backup_r { T stats → { ? . stats verified { = backup_ok T } {} } F _ → {} }
    ? != ( backup_corruption_record ledger ( page_test_category_ops ) backup_ok ) 0 { = exit_code 2 } {}

    : !v IoErr mk_existing ( dir_create existing )
    ?? mk_existing { T _ → {} F _ → = exit_code 3 }
    : !BackupStats NurlDbErr exists_r ( restore_home backup existing )
    : ~ b exists_ok F
    ?? exists_r { T _ → {} F e → { ? == ( backup_corruption_err_code e ) 2 { = exists_ok T } {} } }
    ( nurl_print `backup-target-exists ` ) ? exists_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( backup_corruption_record ledger ( page_test_category_ops ) exists_ok ) 0 { = exit_code 4 } {}

    : String manifest ( manifest_file_path backup )
    : !v IoErr corrupt_manifest ( write_file ( string_data manifest ) `bad-manifest\n` )
    ( string_free manifest )
    ?? corrupt_manifest { F _ → = exit_code 5 T _ → {} }
    : !BackupStats NurlDbErr corrupt_restore ( restore_home backup restored )
    : ~ b corrupt_ok F
    ?? corrupt_restore { T _ → {} F e → { ? == ( backup_corruption_err_code e ) 3 { = corrupt_ok T } {} } }
    ( nurl_print `backup-corrupt-manifest ` ) ? corrupt_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( backup_corruption_record ledger ( page_test_category_corruption ) corrupt_ok ) 0 { = exit_code 6 } {}

    : b source_ok ( backup_corruption_source_ok source )
    ( nurl_print `backup-source-still-readable ` ) ? source_ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( backup_corruption_record ledger ( page_test_category_ops ) source_ok ) 0 { = exit_code 7 } {}

    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 8 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_backup_corruption_dir existing )
    ( cleanup_backup_corruption_dir restored )
    ( cleanup_backup_corruption_dir backup )
    ( cleanup_backup_corruption_dir source )
    ^ exit_code
}
