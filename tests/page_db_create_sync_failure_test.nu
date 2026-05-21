$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_db_create_sync_failure_dir s dir → v {
    : ~ i k 0
    ~ < k 16 {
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

@ print_db_create_sync_result s label !Database NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T db → {
            ( database_free db )
            ( nurl_print `ok` )
        }
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_db_create_sync_failure_test`
    ( cleanup_page_db_create_sync_failure_dir dir )
    ( fault_reset )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            ( fault_fail_next ( fault_wal_sync ) )
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ( print_db_create_sync_result `create-sync-fault` db_r )
            ?? db_r {
                T _ → = exit_code 2
                F e → ?? e { DbRecoveryRequired → {} _ → = exit_code 3 }
            }

            : !Database NurlDbErr retry_r ( env_open_database env `main` )
            ( print_db_create_sync_result `retry-after-create-sync-fault` retry_r )
            ?? retry_r {
                T _ → = exit_code 4
                F e → ?? e { DbRecoveryRequired → {} _ → = exit_code 5 }
            }

            : !v NurlDbErr closed ( env_close env )
            ?? closed {
                T _ → = exit_code 6
                F e → {
                    ( nurl_print `close-after-create-sync-fault ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ?? e { DbRecoveryRequired → {} _ → ? == exit_code 0 { = exit_code 7 } {} }
                }
            }
        }
    }

    ? == exit_code 0 {
        : !Environment NurlDbErr reopened ( env_open cfg )
        ?? reopened {
            F e → {
                ( nurl_print `reopen ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 8
            }
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    F e → {
                        ( nurl_print `reopen-db ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 9
                    }
                    T db2 → {
                        : !v NurlDbErr put_r ( database_put_str db2 `k` `v` )
                        ?? put_r {
                            T _ → ( nurl_print `reopen-db-put ok\n` )
                            F e → {
                                ( nurl_print `reopen-db-put ` )
                                ( nurl_print ( ndb_err_msg e ) )
                                ( nurl_print `\n` )
                                = exit_code 10
                            }
                        }
                        ( database_free db2 )
                    }
                }
                : !v NurlDbErr closed2 ( env_close env2 )
                ?? closed2 {
                    T _ → {}
                    F e → {
                        ( nurl_print `close2 ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        ? == exit_code 0 { = exit_code 11 } {}
                    }
                }
            }
        }
    } {}

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_page_db_create_sync_failure_dir dir )
    ^ exit_code
}
