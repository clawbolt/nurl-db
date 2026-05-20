$ `nurl-db/src/db.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_cleaner_dir s dir → v {
    : ~ i k 0
    ~ < k 96 {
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

@ put_cycle Database db i cycle → !v NurlDbErr {
    : String keep_value ( string_from `keep-` )
    ( string_push_int keep_value cycle )
    : !v NurlDbErr put_keep ( database_put_str db `keep` ( string_data keep_value ) )
    ( string_free keep_value )
    ?? put_keep { F e → ^ @ !v NurlDbErr { F e } T _ → {} }

    : String drop_key ( string_from `drop-` )
    ( string_push_int drop_key cycle )
    : !v NurlDbErr put_drop ( database_put_str db ( string_data drop_key ) `temporary` )
    ?? put_drop {
        F e → {
            ( string_free drop_key )
            ^ @ !v NurlDbErr { F e }
        }
        T _ → {}
    }
    : !b NurlDbErr del_drop ( database_delete_str db ( string_data drop_key ) )
    ( string_free drop_key )
    ?? del_drop {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → ^ @ !v NurlDbErr { T 0 }
    }
}

@ print_cleaner_cycle CleanerStats stats i cycle → v {
    ( nurl_print `cycle ` )
    ( nurl_print ( nurl_str_int cycle ) )
    ( nurl_print ` removed ` )
    ( nurl_print ( nurl_str_int . stats files_removed ) )
    ( nurl_print ` page-bytes ` )
    ( nurl_print ( nurl_str_int . stats page_file_bytes ) )
    ( nurl_print ` free ` )
    ( nurl_print ( nurl_str_int . stats free_pages ) )
    ( nurl_print ` retired ` )
    ( nurl_print ( nurl_str_int . stats retired_pages ) )
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_cleaner_test`
    ( cleanup_page_cleaner_dir dir )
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
                    : ~ i cycle 0
                    ~ < cycle 4 {
                        : !v NurlDbErr cycle_r ( put_cycle db cycle )
                        ?? cycle_r { F e → { ( nurl_print `cycle-write ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                        : !CleanerStats NurlDbErr clean_r ( env_clean env )
                        ?? clean_r {
                            F e → { ( nurl_print `clean ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 }
                            T stats → {
                                ( print_cleaner_cycle stats cycle )
                                ? <= . stats page_file_bytes 0 { = exit_code 5 } {}
                                ? != . stats retired_pages 0 { = exit_code 6 } {}
                            }
                        }
                        = cycle + cycle 1
                    }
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
                        : ?String got ( database_get_str db2 `keep` )
                        ?? got {
                            T value → {
                                ( nurl_print `after-cycles ` )
                                ( nurl_print ( string_data value ) )
                                ( nurl_print `\n` )
                                ? != ( nurl_str_eq ( string_data value ) `keep-3` ) 1 { = exit_code 10 } {}
                                ( string_free value )
                            }
                            F empty → {
                                ( string_free empty )
                                ( nurl_print `after-cycles none\n` )
                                = exit_code 11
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

    ( cleanup_page_cleaner_dir dir )
    ^ exit_code
}
