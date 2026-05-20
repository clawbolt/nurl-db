$ `nurl-db/src/db.nu`
$ `nurl-db/src/backup.nu`
$ `nurl-db/src/fault.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_fault_matrix_dir s dir → v {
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

@ fault_matrix_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_fault ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ fault_matrix_expect_err PageCaseLedger ledger s label !v NurlDbErr r i want → i {
    : ~ b ok F
    ?? r {
        T _ → {}
        F e → {
            ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` )
            ? == ( fault_matrix_err_code e ) want { = ok T } {}
        }
    }
    ^ ( fault_matrix_record ledger ok )
}

@ fault_matrix_err_code NurlDbErr e → i {
    ^ ?? e {
        DbIo → 1
        DbDurabilityAmbiguous → 2
        DbRecoveryRequired → 3
        DbLockConflict → 4
        DbBackupRequiresClosed → 5
        _ → 99
    }
}

@ fault_matrix_expect_get PageCaseLedger ledger s dir s key s expected s label → i {
    : ~ b ok F
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : ?String got ( database_get_str db key )
                    ?? got {
                        T value → {
                            ? == ( nurl_str_eq ( string_data value ) expected ) 1 { = ok T } {}
                            ( string_free value )
                        }
                        F empty → ( string_free empty )
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print label ) ( nurl_print ` db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print label ) ( nurl_print ` open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }
    ( env_config_free cfg )
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `mismatch` ) } ( nurl_print `\n` )
    ^ ( fault_matrix_record ledger ok )
}

@ fault_matrix_expect_missing PageCaseLedger ledger s dir s key s label → i {
    : ~ b ok F
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : ?String got ( database_get_str db key )
                    ?? got {
                        T value → ( string_free value )
                        F empty → { ( string_free empty ) = ok T }
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print label ) ( nurl_print ` db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print label ) ( nurl_print ` open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }
    ( env_config_free cfg )
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `present` ) } ( nurl_print `\n` )
    ^ ( fault_matrix_record ledger ok )
}

@ fault_matrix_case_commit_append PageCaseLedger ledger → i {
    : s dir `nurl_db_page_fault_commit_append`
    ( cleanup_page_fault_matrix_dir dir )
    ( fault_reset )
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr put_r ( transaction_put_str tx db `lost` `value` )
                            ?? put_r { F _ → = failures + failures 1 T _ → {} }
                            ( fault_fail_next ( fault_wal_append ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            ? != ( fault_matrix_expect_err ledger `wal-append-before-commit` commit_r 1 ) 0 { = failures + failures 1 } {}
                            ( transaction_free tx )
                        }
                        F _ → = failures + failures 1
                    }
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )
    ? != ( fault_matrix_expect_missing ledger dir `lost` `wal-append-reopen-missing` ) 0 { = failures + failures 1 } {}
    ( cleanup_page_fault_matrix_dir dir )
    ^ failures
}

@ fault_matrix_case_commit_sync PageCaseLedger ledger → i {
    : s dir `nurl_db_page_fault_commit_sync`
    ( cleanup_page_fault_matrix_dir dir )
    ( fault_reset )
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr put_r ( transaction_put_str tx db `ambiguous` `value` )
                            ?? put_r { F _ → = failures + failures 1 T _ → {} }
                            ( fault_fail_next ( fault_wal_sync ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            ? != ( fault_matrix_expect_err ledger `wal-sync-after-commit-append` commit_r 2 ) 0 { = failures + failures 1 } {}
                            ( transaction_free tx )
                        }
                        F _ → = failures + failures 1
                    }
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )
    ? != ( fault_matrix_expect_get ledger dir `ambiguous` `value` `wal-sync-reopen-visible` ) 0 { = failures + failures 1 } {}
    ( cleanup_page_fault_matrix_dir dir )
    ^ failures
}

@ fault_matrix_case_commit_apply PageCaseLedger ledger → i {
    : s dir `nurl_db_page_fault_commit_apply`
    ( cleanup_page_fault_matrix_dir dir )
    ( fault_reset )
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr put_r ( transaction_put_str tx db `apply` `value` )
                            ?? put_r { F _ → = failures + failures 1 T _ → {} }
                            ( fault_fail_next ( fault_commit_apply ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            ? != ( fault_matrix_expect_err ledger `commit-apply-after-log` commit_r 3 ) 0 { = failures + failures 1 } {}
                            ( transaction_free tx )
                        }
                        F _ → = failures + failures 1
                    }
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → = failures + failures 1 F _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )
    ? != ( fault_matrix_expect_get ledger dir `apply` `value` `commit-apply-recovered` ) 0 { = failures + failures 1 } {}
    ( cleanup_page_fault_matrix_dir dir )
    ^ failures
}

@ fault_matrix_case_checkpoint PageCaseLedger ledger i point s label → i {
    : String dir_s ( string_from `nurl_db_page_fault_checkpoint_` )
    ( string_push_str dir_s label )
    : s dir ( string_data dir_s )
    ( cleanup_page_fault_matrix_dir dir )
    ( fault_reset )
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `kept` label )
                    ?? put_r { F _ → = failures + failures 1 T _ → {} }
                    ( fault_fail_next point )
                    : !i NurlDbErr cp_r ( env_checkpoint env )
                    : ~ b ok F
                    ?? cp_r {
                        T _ → {}
                        F e → { ? == ( fault_matrix_err_code e ) 1 { = ok T } {} }
                    }
                    ( nurl_print `checkpoint-` ) ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `i/o error` ) } { ( nurl_print `unexpected` ) } ( nurl_print `\n` )
                    ? != ( fault_matrix_record ledger ok ) 0 { = failures + failures 1 } {}
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )
    ? != ( fault_matrix_expect_get ledger dir `kept` label `checkpoint-reopen-visible` ) 0 { = failures + failures 1 } {}
    ( cleanup_page_fault_matrix_dir dir )
    ( string_free dir_s )
    ^ failures
}

@ fault_matrix_case_backup PageCaseLedger ledger → i {
    : s dir `nurl_db_page_fault_backup_source`
    : s backup_dir `nurl_db_page_fault_backup_target`
    ( cleanup_page_fault_matrix_dir dir )
    ( cleanup_page_fault_matrix_dir backup_dir )
    ( fault_reset )
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `backup` `safe` )
                    ?? put_r { F _ → = failures + failures 1 T _ → {} }
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → = failures + failures 1 }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )
    ( fault_fail_next ( fault_backup ) )
    : !BackupStats NurlDbErr backup_r ( backup_home dir backup_dir )
    : ~ b ok F
    ?? backup_r {
        T _ → {}
        F e → { ? == ( fault_matrix_err_code e ) 1 { = ok T } {} }
    }
    ( nurl_print `backup-fault ` ) ? ok { ( nurl_print `i/o error` ) } { ( nurl_print `unexpected` ) } ( nurl_print `\n` )
    ? != ( fault_matrix_record ledger ok ) 0 { = failures + failures 1 } {}
    ? != ( fault_matrix_expect_get ledger dir `backup` `safe` `backup-source-reopen-visible` ) 0 { = failures + failures 1 } {}
    ( cleanup_page_fault_matrix_dir backup_dir )
    ( cleanup_page_fault_matrix_dir dir )
    ^ failures
}

@ main → i {
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    ? != ( fault_matrix_case_commit_append ledger ) 0 { = exit_code 1 } {}
    ? != ( fault_matrix_case_commit_sync ledger ) 0 { = exit_code 2 } {}
    ? != ( fault_matrix_case_commit_apply ledger ) 0 { = exit_code 3 } {}
    ? != ( fault_matrix_case_checkpoint ledger ( fault_checkpoint_append ) `checkpoint-append` ) 0 { = exit_code 4 } {}
    ? != ( fault_matrix_case_checkpoint ledger ( fault_checkpoint_sync ) `checkpoint-sync` ) 0 { = exit_code 5 } {}
    ? != ( fault_matrix_case_checkpoint ledger ( fault_page_write ) `page-write` ) 0 { = exit_code 6 } {}
    ? != ( fault_matrix_case_checkpoint ledger ( fault_page_sync ) `page-sync` ) 0 { = exit_code 7 } {}
    ? != ( fault_matrix_case_backup ledger ) 0 { = exit_code 8 } {}
    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 9 } {}
    ( page_case_ledger_free ledger )
    ( fault_reset )
    ^ exit_code
}
