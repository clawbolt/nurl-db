$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_multi_db_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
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

@ check_db_value Database db s key s expected s label → i {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?String got ( database_get_str db key )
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
    : s dir `nurl_db_page_multi_database_test`
    ( cleanup_page_multi_db_dir dir )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            : !Database NurlDbErr db1_r ( env_open_database env `alpha` )
            : !Database NurlDbErr db2_r ( env_open_database env `beta` )
            ?? db1_r {
                F e → { ( nurl_print `db1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 }
                T db1 → {
                    ?? db2_r {
                        F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 }
                        T db2 → {
                            : !v NurlDbErr p1 ( database_put_str db1 `same-key` `alpha-value` )
                            : !v NurlDbErr p2 ( database_put_str db2 `same-key` `beta-value` )
                            ?? p1 { T _ → {} F e → { ( nurl_print `put1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } }
                            ?? p2 { T _ → {} F e → { ( nurl_print `put2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } }
                            : !i NurlDbErr cp ( env_checkpoint env )
                            ?? cp {
                                T lsn → { ( nurl_print `checkpoint ` ) ( nurl_print ( nurl_str_int lsn ) ) ( nurl_print `\n` ) }
                                F e → { ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 6 }
                            }
                            ( database_free db2 )
                        }
                    }
                    ( database_free db1 )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 } }
        }
    }
    ( env_config_free cfg )

    ? == exit_code 0 {
        : EnvConfig cfg2 ( env_config_default dir )
        = . cfg2 engine @ StorageEngine { PageV2 }
        = . cfg2 durability @ DurabilityPolicy { Sync }
        : !Environment NurlDbErr reopened ( env_open cfg2 )
        ?? reopened {
            F e → {
                ( nurl_print `reopen ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 8
            }
            T env2 → {
                : !Database NurlDbErr db1b_r ( env_open_database env2 `alpha` )
                : !Database NurlDbErr db2b_r ( env_open_database env2 `beta` )
                ?? db1b_r {
                    F e → { ( nurl_print `db1-reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 9 }
                    T db1b → {
                        ?? db2b_r {
                            F e → { ( nurl_print `db2-reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 }
                            T db2b → {
                                ? != ( check_db_value db1b `same-key` `alpha-value` `alpha` ) 0 { = exit_code 11 } {}
                                ? != ( check_db_value db2b `same-key` `beta-value` `beta` ) 0 { = exit_code 12 } {}
                                ( database_free db2b )
                            }
                        }
                        ( database_free db1b )
                    }
                }
                : !v NurlDbErr closed2 ( env_close env2 )
                ?? closed2 { T _ → {} F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 13 } }
            }
        }
        ( env_config_free cfg2 )
    } {}

    ( cleanup_page_multi_db_dir dir )
    ^ exit_code
}
