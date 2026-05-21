$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_durability_class_dir s dir → v {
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

@ durability_class_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_fault ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ durability_class_err_code NurlDbErr e → i {
    ^ ?? e {
        DbIo → 1
        DbDurabilityAmbiguous → 2
        DbRecoveryRequired → 3
        DbLockConflict → 4
        DbChecksumMismatch → 5
        DbBadMagic → 5
        DbLengthMismatch → 5
        _ → 99
    }
}

@ durability_class_reopen_get s dir s key s want → b {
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
                            ? == ( nurl_str_eq ( string_data value ) want ) 1 { = ok T } {}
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

@ durability_class_reopen_missing s dir s key → b {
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

@ durability_class_open_put s dir s key s value → !v NurlDbErr {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( env_config_free cfg )
            ^ @ !v NurlDbErr { F e }
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    : !v NurlDbErr _ ( env_close env )
                    ( env_config_free cfg )
                    ^ @ !v NurlDbErr { F e }
                }
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db key value )
                    ( database_free db )
                    ?? put_r {
                        F e → {
                            : !v NurlDbErr _ ( env_close env )
                            ( env_config_free cfg )
                            ^ @ !v NurlDbErr { F e }
                        }
                        T _ → {}
                    }
                    : !v NurlDbErr close_r ( env_close env )
                    ( env_config_free cfg )
                    ^ close_r
                }
            }
        }
    }
}

@ durability_class_case_committed PageCaseLedger ledger → i {
    : s dir `nurl_db_page_class_committed`
    ( cleanup_durability_class_dir dir )
    : ~ i failures 0
    : !v NurlDbErr put_r ( durability_class_open_put dir `k` `v` )
    : ~ b ok F
    ?? put_r { T _ → { ? ( durability_class_reopen_get dir `k` `v` ) { = ok T } {} } F _ → {} }
    ( nurl_print `class-committed-visible ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( durability_class_record ledger ok ) 0 { = failures + failures 1 } {}
    ( cleanup_durability_class_dir dir )
    ^ failures
}

@ durability_class_case_no_durable_change PageCaseLedger ledger → i {
    : s dir `nurl_db_page_class_no_durable`
    ( cleanup_durability_class_dir dir )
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
                            : !v NurlDbErr put_r ( transaction_put_str tx db `k` `lost` )
                            ?? put_r { F _ → = failures + failures 1 T _ → {} }
                            ( fault_fail_next ( fault_wal_append ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            : ~ b err_ok F
                            ?? commit_r { T _ → {} F e → { ? == ( durability_class_err_code e ) 1 { = err_ok T } {} } }
                            ? != ( durability_class_record ledger err_ok ) 0 { = failures + failures 1 } {}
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
    : b missing ( durability_class_reopen_missing dir `k` )
    ( nurl_print `class-no-durable-change ` ) ? missing { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( durability_class_record ledger missing ) 0 { = failures + failures 1 } {}
    ( cleanup_durability_class_dir dir )
    ^ failures
}

@ durability_class_case_ambiguous PageCaseLedger ledger → i {
    : s dir `nurl_db_page_class_ambiguous`
    ( cleanup_durability_class_dir dir )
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
                            : !v NurlDbErr put_r ( transaction_put_str tx db `k` `ambiguous` )
                            ?? put_r { F _ → = failures + failures 1 T _ → {} }
                            ( fault_fail_next ( fault_wal_sync ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            : ~ b err_ok F
                            ?? commit_r { T _ → {} F e → { ? == ( durability_class_err_code e ) 2 { = err_ok T } {} } }
                            ? != ( durability_class_record ledger err_ok ) 0 { = failures + failures 1 } {}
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
    : b visible ( durability_class_reopen_get dir `k` `ambiguous` )
    ( nurl_print `class-durability-ambiguous ` ) ? visible { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( durability_class_record ledger visible ) 0 { = failures + failures 1 } {}
    ( cleanup_durability_class_dir dir )
    ^ failures
}

@ durability_class_case_recovery_required PageCaseLedger ledger → i {
    : s dir `nurl_db_page_class_recovery_required`
    ( cleanup_durability_class_dir dir )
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
                            : !v NurlDbErr put_r ( transaction_put_str tx db `k` `recovered` )
                            ?? put_r { F _ → = failures + failures 1 T _ → {} }
                            ( fault_fail_next ( fault_commit_apply ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            : ~ b err_ok F
                            ?? commit_r { T _ → {} F e → { ? == ( durability_class_err_code e ) 3 { = err_ok T } {} } }
                            ? != ( durability_class_record ledger err_ok ) 0 { = failures + failures 1 } {}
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
    : b recovered ( durability_class_reopen_get dir `k` `recovered` )
    ( nurl_print `class-recovery-required-reopen ` ) ? recovered { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( durability_class_record ledger recovered ) 0 { = failures + failures 1 } {}
    ( cleanup_durability_class_dir dir )
    ^ failures
}

@ durability_class_case_lock_conflict PageCaseLedger ledger → i {
    : s dir `nurl_db_page_class_lock_conflict`
    ( cleanup_durability_class_dir dir )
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
                    : !Transaction NurlDbErr tx1_r ( transaction_begin env )
                    : !Transaction NurlDbErr tx2_r ( transaction_begin env )
                    ?? tx1_r {
                        T tx1 → {
                            ?? tx2_r {
                                T tx2 → {
                                    : !v NurlDbErr p1 ( transaction_put_str tx1 db `same` `one` )
                                    ?? p1 { F _ → = failures + failures 1 T _ → {} }
                                    : !v NurlDbErr p2 ( transaction_put_str tx2 db `same` `two` )
                                    : ~ b ok F
                                    ?? p2 { T _ → {} F e → { ? == ( durability_class_err_code e ) 4 { = ok T } {} } }
                                    ( nurl_print `class-lock-conflict ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
                                    ? != ( durability_class_record ledger ok ) 0 { = failures + failures 1 } {}
                                    : !v NurlDbErr _a ( transaction_abort tx2 )
                                    ( transaction_free tx2 )
                                }
                                F _ → = failures + failures 1
                            }
                            : !v NurlDbErr _b ( transaction_abort tx1 )
                            ( transaction_free tx1 )
                        }
                        F _ → = failures + failures 1
                    }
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
    ( cleanup_durability_class_dir dir )
    ^ failures
}

@ durability_class_append_tail s dir → v {
    : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids dir )
    ?? ids_r {
        T ids → {
            : i n ( vec_len [i] ids )
            ? > n 0 {
                : ?i last_opt ( vec_get [i] ids - n 1 )
                ?? last_opt {
                    T file_id → {
                        : String path ( log_file_path dir file_id )
                        : ( Vec u ) tail ( bytes_from_str `tail` )
                        : !v IoErr _ ( append_file_bytes ( string_data path ) tail )
                        ( vec_free [u] tail )
                        ( string_free path )
                    }
                    F _ → {}
                }
            } {}
            ( vec_free [i] ids )
        }
        F _ → {}
    }
}

@ durability_class_flip_log_byte s dir → v {
    : String path ( log_file_path dir 0 )
    : !( Vec u ) IoErr read_r ( read_file_bytes ( string_data path ) )
    ?? read_r {
        T bytes → {
            ? > ( vec_len [u] bytes ) 39 {
                ( vec_set [u] bytes 39 # u 123 )
                : !v IoErr _ ( write_file_bytes ( string_data path ) bytes )
            } {}
            ( vec_free [u] bytes )
        }
        F _ → {}
    }
    ( string_free path )
}

@ durability_class_case_recoverable_tail PageCaseLedger ledger → i {
    : s dir `nurl_db_page_class_tail`
    ( cleanup_durability_class_dir dir )
    : ~ i failures 0
    : !v NurlDbErr put_r ( durability_class_open_put dir `k` `v` )
    ?? put_r { T _ → {} F _ → = failures + failures 1 }
    ( durability_class_append_tail dir )
    : b ok ( durability_class_reopen_get dir `k` `v` )
    ( nurl_print `class-recoverable-tail ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( durability_class_record ledger ok ) 0 { = failures + failures 1 } {}
    ( cleanup_durability_class_dir dir )
    ^ failures
}

@ durability_class_case_hard_corruption PageCaseLedger ledger → i {
    : s dir `nurl_db_page_class_corrupt`
    ( cleanup_durability_class_dir dir )
    : ~ i failures 0
    : !v NurlDbErr put_r ( durability_class_open_put dir `k` `v` )
    ?? put_r { T _ → {} F _ → = failures + failures 1 }
    ( durability_class_flip_log_byte dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    : ~ b ok F
    ?? opened {
        T env → {
            : !v NurlDbErr _ ( env_close env )
        }
        F e → { ? == ( durability_class_err_code e ) 5 { = ok T } {} }
    }
    ( env_config_free cfg )
    ( nurl_print `class-hard-corruption ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `fail` ) } ( nurl_print `\n` )
    ? != ( durability_class_record ledger ok ) 0 { = failures + failures 1 } {}
    ( cleanup_durability_class_dir dir )
    ^ failures
}

@ main → i {
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    ? != ( durability_class_case_committed ledger ) 0 { = exit_code 1 } {}
    ? != ( durability_class_case_no_durable_change ledger ) 0 { = exit_code 2 } {}
    ? != ( durability_class_case_ambiguous ledger ) 0 { = exit_code 3 } {}
    ? != ( durability_class_case_recovery_required ledger ) 0 { = exit_code 4 } {}
    ? != ( durability_class_case_lock_conflict ledger ) 0 { = exit_code 5 } {}
    ? != ( durability_class_case_recoverable_tail ledger ) 0 { = exit_code 6 } {}
    ? != ( durability_class_case_hard_corruption ledger ) 0 { = exit_code 7 } {}
    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 8 } {}
    ( page_case_ledger_free ledger )
    ( fault_reset )
    ^ exit_code
}
