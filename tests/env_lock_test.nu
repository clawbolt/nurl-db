$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/fs.nu`

@ cleanup_production_env_dir s dir → v {
    : ~ i k 0
    ~ < k 5 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    : String page_path ( page_file_path dir )
    ? ( file_exists ( string_data page_path ) ) {
        : !v IoErr _ ( file_delete ( string_data page_path ) )
    } {}
    ( string_free page_path )
    : String manifest ( manifest_file_path dir )
    ? ( file_exists ( string_data manifest ) ) {
        : !v IoErr _ ( file_delete ( string_data manifest ) )
    } {}
    ( string_free manifest )
    : String lock_path ( env_owner_lock_path dir )
    ? ( file_exists ( string_data lock_path ) ) {
        : !v IoErr _ ( dir_remove ( string_data lock_path ) )
    } {}
    ( string_free lock_path )
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ main → i {
    : s dir `nurl_db_env_lock_test`
    ( cleanup_production_env_dir dir )
    : ~ i exit_code 0

    : !v IoErr _home ( dir_create dir )
    : String manual_lock ( env_owner_lock_path dir )
    : !v IoErr _lock ( dir_create ( string_data manual_lock ) )
    : EnvConfig blocked_cfg ( env_config_default dir )
    = . blocked_cfg engine @ StorageEngine { PageV2 }
    = . blocked_cfg production T
    : !Environment NurlDbErr blocked ( env_open blocked_cfg )
    ?? blocked {
        T env → {
            ( nurl_print `manual-lock unexpected\n` )
            : !v NurlDbErr _ ( env_close env )
            = exit_code 10
        }
        F e → {
            ( nurl_print `manual-lock ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e {
                DbEnvOpen → {}
                _ → = exit_code 11
            }
        }
    }
    ( env_config_free blocked_cfg )
    : !v IoErr _unlock ( dir_remove ( string_data manual_lock ) )
    ( string_free manual_lock )

    ? == exit_code 0 {
        : EnvConfig cfg ( env_config_default dir )
        = . cfg engine @ StorageEngine { PageV2 }
        = . cfg production T
        : !Environment NurlDbErr opened ( env_open cfg )
        ?? opened {
            F e → {
                ( nurl_print `open ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 20
            }
            T env → {
                : String lock_path ( env_owner_lock_path dir )
                ( nurl_print `lock-held ` )
                ( nurl_print ? ( file_exists ( string_data lock_path ) ) `T` `F` )
                ( nurl_print `\n` )
                ? ! ( file_exists ( string_data lock_path ) ) { = exit_code 21 } {}
                : !Environment NurlDbErr dup ( env_open cfg )
                ?? dup {
                    T dup_env → {
                        ( nurl_print `duplicate unexpected\n` )
                        : !v NurlDbErr _ ( env_close dup_env )
                        = exit_code 22
                    }
                    F e → {
                        ( nurl_print `duplicate ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        ?? e { DbEnvOpen → {} _ → = exit_code 23 }
                    }
                }
                : !v NurlDbErr closed ( env_close env )
                ?? closed { T _ → {} F _ → = exit_code 24 }
                ( nurl_print `lock-after-close ` )
                ( nurl_print ? ( file_exists ( string_data lock_path ) ) `T` `F` )
                ( nurl_print `\n` )
                ? ( file_exists ( string_data lock_path ) ) { = exit_code 25 } {}
                ( string_free lock_path )
            }
        }

        ? == exit_code 0 {
            : !Environment NurlDbErr lock_fault_opened ( env_open cfg )
            ?? lock_fault_opened {
                F e → {
                    ( nurl_print `lock-fault-open ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 30
                }
                T env_lock_fault → {
                    : String lock_path2 ( env_owner_lock_path dir )
                    ( fault_fail_next ( fault_lock_cleanup ) )
                    : !v NurlDbErr close_lock_fault ( env_close env_lock_fault )
                    ?? close_lock_fault {
                        T _ → {
                            ( nurl_print `close-lock-cleanup unexpected\n` )
                            = exit_code 31
                        }
                        F e → {
                            ( nurl_print `close-lock-cleanup ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            ?? e { DbIo → {} _ → = exit_code 32 }
                        }
                    }
                    ? ! ( file_exists ( string_data lock_path2 ) ) { = exit_code 33 } {}
                    : !Environment NurlDbErr dup_lock_fault ( env_open cfg )
                    ?? dup_lock_fault {
                        T dup_env → {
                            ( nurl_print `duplicate-after-lock-cleanup unexpected\n` )
                            : !v NurlDbErr _ ( env_close dup_env )
                            = exit_code 34
                        }
                        F e → {
                            ( nurl_print `duplicate-after-lock-cleanup ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            ?? e { DbEnvOpen → {} _ → = exit_code 35 }
                        }
                    }
                    : !v NurlDbErr close_lock_retry ( env_close env_lock_fault )
                    ?? close_lock_retry {
                        F e → {
                            ( nurl_print `close-lock-retry ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 36
                        }
                        T _ → {}
                    }
                    ? ( file_exists ( string_data lock_path2 ) ) { = exit_code 37 } {}
                    ( string_free lock_path2 )
                }
            }
        } {}
        ( env_config_free cfg )
    } {}

    ( fault_reset )
    ( cleanup_production_env_dir dir )
    ^ exit_code
}
