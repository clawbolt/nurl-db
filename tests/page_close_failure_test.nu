$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_close_failure_dir s dir → v {
    : ~ i k 0
    ~ < k 16 {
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

@ print_close_failure_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ print_close_failure_get Database db s key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ( nurl_print ( string_data value ) )
            ( string_free value )
        }
        F empty → {
            ( string_free empty )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_close_failure_test`
    ( cleanup_page_close_failure_dir dir )
    ( fault_reset )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : ~ i exit_code 0

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `close-key` `survives` )
                    ( print_close_failure_v `put-before-close-fault` put_r )
                    ?? put_r { F _ → = exit_code 3 T _ → {} }
                    ( database_free db )
                }
            }

            : String lock_path ( env_owner_lock_path dir )
            ( fault_fail_next ( fault_close ) )
            : !v NurlDbErr close_fault ( env_close env )
            ( print_close_failure_v `close-fault` close_fault )
            ?? close_fault {
                T _ → = exit_code 10
                F e → ?? e { DbIo → {} _ → = exit_code 11 }
            }

            ( nurl_print `lock-after-close-fault ` )
            ( nurl_print ? ( file_exists ( string_data lock_path ) ) `T` `F` )
            ( nurl_print `\n` )
            ? ! ( file_exists ( string_data lock_path ) ) { = exit_code 12 } {}

            : !Environment NurlDbErr dup_r ( env_open cfg )
            ?? dup_r {
                T dup → {
                    ( nurl_print `duplicate-after-close-fault unexpected\n` )
                    : !v NurlDbErr _ ( env_close dup )
                    = exit_code 13
                }
                F e → {
                    ( nurl_print `duplicate-after-close-fault ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ?? e { DbEnvOpen → {} _ → = exit_code 14 }
                }
            }

            : !Database NurlDbErr still_r ( env_open_database env `main` )
            ?? still_r {
                F e → {
                    ( nurl_print `db-after-close-fault ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 15
                }
                T still_db → {
                    ( print_close_failure_get still_db `close-key` `visible-after-close-fault` )
                    : ?String still_value ( database_get_str still_db `close-key` )
                    ?? still_value {
                        T value → {
                            ? != ( nurl_str_eq ( string_data value ) `survives` ) 1 { = exit_code 16 } {}
                            ( string_free value )
                        }
                        F empty → { ( string_free empty ) = exit_code 17 }
                    }
                    ( database_free still_db )
                }
            }

            : !v NurlDbErr close_retry ( env_close env )
            ( print_close_failure_v `close-retry` close_retry )
            ?? close_retry { F _ → = exit_code 18 T _ → {} }
            ( nurl_print `lock-after-close-retry ` )
            ( nurl_print ? ( file_exists ( string_data lock_path ) ) `T` `F` )
            ( nurl_print `\n` )
            ? ( file_exists ( string_data lock_path ) ) { = exit_code 19 } {}
            ( string_free lock_path )
        }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        F e → {
            ( nurl_print `reopen ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ? == exit_code 0 { = exit_code 20 } {}
        }
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_close_failure_get db2 `close-key` `reopen-after-close-retry` )
                    : ?String reopened_value ( database_get_str db2 `close-key` )
                    ?? reopened_value {
                        T value → {
                            ? != ( nurl_str_eq ( string_data value ) `survives` ) 1 { = exit_code 21 } {}
                            ( string_free value )
                        }
                        F empty → { ( string_free empty ) = exit_code 22 }
                    }
                    ( database_free db2 )
                }
                F e → {
                    ( nurl_print `db2 ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ? == exit_code 0 { = exit_code 23 } {}
                }
            }
            : !v NurlDbErr close2 ( env_close env2 )
            ?? close2 {
                T _ → {}
                F e → {
                    ( nurl_print `close2 ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ? == exit_code 0 { = exit_code 24 } {}
                }
            }
        }
    }

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_page_close_failure_dir dir )
    ^ exit_code
}
