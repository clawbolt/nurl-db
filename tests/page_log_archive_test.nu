$ `nurl-db/src/db.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_log_archive_dir s dir → v {
    : ~ i k 0
    ~ < k 128 {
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

@ archive_put_many Database db i count → !v NurlDbErr {
    : ~ i i 0
    ~ < i count {
        : String value ( string_from `archive-` )
        ( string_push_int value i )
        : !v NurlDbErr put_r ( database_put_str db `key` ( string_data value ) )
        ( string_free value )
        ?? put_r {
            F e → ^ @ !v NurlDbErr { F e }
            T _ → {}
        }
        = i + i 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ expect_archive_value Database db s expected s label → i {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?String got ( database_get_str db `key` )
    ?? got {
        T value → {
            ( nurl_print ( string_data value ) )
            ( nurl_print `\n` )
            : i ok ( nurl_str_eq ( string_data value ) expected )
            ( string_free value )
            ? == ok 1 { ^ 0 } {}
            ^ 1
        }
        F empty → {
            ( string_free empty )
            ( nurl_print `none\n` )
            ^ 1
        }
    }
}

@ main → i {
    : s dir `nurl_db_page_log_archive_test`
    ( cleanup_page_log_archive_dir dir )
    ( fault_reset )
    : ~ i exit_code 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg log_file_max 128

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 }
                T db → {
                    : !v NurlDbErr writes ( archive_put_many db 50 )
                    ?? writes { F e → { ( nurl_print `writes ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                    ( fault_fail_after ( fault_cleaner_delete ) 1 )
                    : !CleanerStats NurlDbErr interrupted ( env_clean env )
                    ?? interrupted {
                        T stats → {
                            ( nurl_print `interrupted-clean unexpected ` )
                            ( nurl_print ( nurl_str_int . stats files_removed ) )
                            ( nurl_print `\n` )
                            = exit_code 4
                        }
                        F e → {
                            ( nurl_print `interrupted-clean ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            ?? e { DbIo → {} _ → = exit_code 5 }
                        }
                    }
                    ( fault_reset )
                    ? != ( expect_archive_value db `archive-49` `after-interrupted-clean` ) 0 { = exit_code 6 } {}
                    ( database_free db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 } T _ → {} }
        }
    }
    ( env_config_free cfg )

    ? == exit_code 0 {
        : EnvConfig cfg2 ( env_config_default dir )
        = . cfg2 engine @ StorageEngine { PageV2 }
        = . cfg2 durability @ DurabilityPolicy { Sync }
        = . cfg2 log_file_max 128
        : !Environment NurlDbErr reopened ( env_open cfg2 )
        ?? reopened {
            F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 8 }
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 9 }
                    T db2 → {
                        ? != ( expect_archive_value db2 `archive-49` `after-reopen-interrupted` ) 0 { = exit_code 10 } {}
                        : !CleanerStats NurlDbErr clean_r ( env_clean env2 )
                        ?? clean_r {
                            F e → { ( nurl_print `clean2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 11 }
                            T stats → {
                                ( nurl_print `clean2 removed ` )
                                ( nurl_print ( nurl_str_int . stats files_removed ) )
                                ( nurl_print ` retained ` )
                                ( nurl_print ( nurl_str_int . stats retained_log_files ) )
                                ( nurl_print `\n` )
                            }
                        }
                        ( database_free db2 )
                    }
                }
                : !v NurlDbErr close2 ( env_close env2 )
                ?? close2 { F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 12 } T _ → {} }
            }
        }
        ( env_config_free cfg2 )
    } {}

    ( fault_reset )
    ( cleanup_page_log_archive_dir dir )
    ^ exit_code
}
