$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_close_manifest_failure_dir s dir → v {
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

@ print_close_manifest_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_close_manifest_failure_test`
    ( cleanup_page_close_manifest_failure_dir dir )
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
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `k` `v` )
                    ( print_close_manifest_v `put-before-manifest-close-fault` put_r )
                    ?? put_r { F _ → = exit_code 3 T _ → {} }
                    ( database_free db )
                }
            }

            ? == exit_code 0 {
                ( fault_fail_next ( fault_manifest_write ) )
                : !v NurlDbErr close_r ( env_close env )
                ( print_close_manifest_v `close-manifest-fault` close_r )
                ?? close_r { F _ → = exit_code 4 T _ → {} }
            } {}
        }
    }

    ? == exit_code 0 {
        : String lock_path ( env_owner_lock_path dir )
        ( nurl_print `lock-after-manifest-close-fault ` )
        ( nurl_print ? ( file_exists ( string_data lock_path ) ) `T` `F` )
        ( nurl_print `\n` )
        ? ( file_exists ( string_data lock_path ) ) { = exit_code 5 } {}
        ( string_free lock_path )
    } {}

    ? == exit_code 0 {
        : String manifest ( manifest_file_path dir )
        : !String IoErr manifest_r ( read_file ( string_data manifest ) )
        ( string_free manifest )
        ?? manifest_r {
            F _ → {
                ( nurl_print `manifest-read-failed\n` )
                = exit_code 6
            }
            T content → {
                ( nurl_print `manifest-after-fault ` )
                ( nurl_print ? ( string_contains content `state=dirty` ) `dirty` `not-dirty` )
                ( nurl_print `\n` )
                ? ! ( string_contains content `state=dirty` ) { = exit_code 7 } {}
                ? ( string_contains content `state=clean` ) { = exit_code 8 } {}
                ( string_free content )
            }
        }
    } {}

    ? == exit_code 0 {
        : !Environment NurlDbErr reopened ( env_open cfg )
        ?? reopened {
            F e → {
                ( nurl_print `reopen ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 9
            }
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    F e → {
                        ( nurl_print `db2 ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 10
                    }
                    T db2 → {
                        : ?String got ( database_get_str db2 `k` )
                        ?? got {
                            F empty → {
                                ( string_free empty )
                                ( nurl_print `reopen-value none\n` )
                                = exit_code 11
                            }
                            T value → {
                                ( nurl_print `reopen-value ` )
                                ( nurl_print ( string_data value ) )
                                ( nurl_print `\n` )
                                ? != ( nurl_str_eq ( string_data value ) `v` ) 1 { = exit_code 12 } {}
                                ( string_free value )
                            }
                        }
                        ( database_free db2 )
                    }
                }
                : !v NurlDbErr close2 ( env_close env2 )
                ?? close2 {
                    T _ → {}
                    F e → {
                        ( nurl_print `close2 ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        ? == exit_code 0 { = exit_code 13 } {}
                    }
                }
            }
        }
    } {}

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_page_close_manifest_failure_dir dir )
    ^ exit_code
}
