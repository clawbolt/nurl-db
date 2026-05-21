$ `nurl-db/src/db.nu`
$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_checkpoint_retention_dir s dir → v {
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

@ put_hot_values Database db i count → !v NurlDbErr {
    : ~ i i 0
    ~ < i count {
        : String value ( string_from `value-` )
        ( string_push_int value i )
        : !v NurlDbErr put_r ( database_put_str db `hot` ( string_data value ) )
        ( string_free value )
        ?? put_r {
            F e → ^ @ !v NurlDbErr { F e }
            T _ → {}
        }
        = i + i 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ min_log_file_id s dir → !i NurlDbErr {
    : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids dir )
    ?? ids_r {
        F e → ^ @ !i NurlDbErr { F e }
        T ids → {
            : ~ i min_id 999999
            : ~ i k 0
            ~ < k ( vec_len [i] ids ) {
                : ?i got ( vec_get [i] ids k )
                ?? got {
                    T id → ? < id min_id { = min_id id } {}
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free [i] ids )
            ^ @ !i NurlDbErr { T min_id }
        }
    }
}

@ main → i {
    : s dir `nurl_db_page_checkpoint_retention_test`
    ( cleanup_page_checkpoint_retention_dir dir )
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
                    : !v NurlDbErr writes ( put_hot_values db 40 )
                    ?? writes { F e → { ( nurl_print `writes ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                    : !CleanerStats NurlDbErr clean_r ( env_clean env )
                    ?? clean_r {
                        F e → { ( nurl_print `clean ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 }
                        T stats → {
                            ( nurl_print `retention removed ` )
                            ( nurl_print ( nurl_str_int . stats files_removed ) )
                            ( nurl_print ` checkpoint-file ` )
                            ( nurl_print ( nurl_str_int . stats checkpoint_file ) )
                            ( nurl_print ` retained ` )
                            ( nurl_print ( nurl_str_int . stats retained_log_files ) )
                            ( nurl_print `\n` )
                            ? <= . stats files_removed 0 { = exit_code 5 } {}
                            ? != . stats files_after . stats retained_log_files { = exit_code 6 } {}
                            : !i NurlDbErr min_r ( min_log_file_id dir )
                            ?? min_r {
                                F e → { ( nurl_print `min ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 }
                                T min_id → {
                                    ( nurl_print `min-file ` )
                                    ( nurl_print ( nurl_str_int min_id ) )
                                    ( nurl_print `\n` )
                                    ? < min_id . stats checkpoint_file { = exit_code 8 } {}
                                }
                            }
                        }
                    }
                    ( database_free db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 9 } T _ → {} }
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
            F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 }
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 11 }
                    T db2 → {
                        : ?String got ( database_get_str db2 `hot` )
                        ?? got {
                            T value → {
                                ( nurl_print `after-clean ` )
                                ( nurl_print ( string_data value ) )
                                ( nurl_print `\n` )
                                ? != ( nurl_str_eq ( string_data value ) `value-39` ) 1 { = exit_code 12 } {}
                                ( string_free value )
                            }
                            F empty → {
                                ( string_free empty )
                                ( nurl_print `after-clean none\n` )
                                = exit_code 13
                            }
                        }
                        ( database_free db2 )
                    }
                }
                : !v NurlDbErr close2 ( env_close env2 )
                ?? close2 { F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 14 } T _ → {} }
            }
        }
        ( env_config_free cfg2 )
    } {}

    ( cleanup_page_checkpoint_retention_dir dir )
    ^ exit_code
}
