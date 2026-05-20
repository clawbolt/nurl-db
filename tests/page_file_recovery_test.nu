$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_file_recovery_dir s dir → v {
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
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ latest_page_checkpoint_version s dir → i {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home dir )
    ?? scan_r {
        F _ → ^ -1
        T scan → {
            : ~ i version -1
            : ~ i k 0
            ~ < k ( vec_len [NdbRecord] . scan records ) {
                : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
                ?? got {
                    T rec → {
                        ? == . rec kind ( ndb_record_page_checkpoint ) {
                            : !i NurlDbErr v_r ( page_catalog_payload_version . rec payload )
                            ?? v_r { T v → = version v F _ → {} }
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( log_scan_result_free scan )
            ^ version
        }
    }
}

@ print_get_str s label Database db s key → v {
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
    : s dir `nurl_db_page_file_recovery_test`
    ( cleanup_page_file_recovery_dir dir )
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
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : !v NurlDbErr p1 ( database_put_str db `a` `one` )
                    : !v NurlDbErr p2 ( database_put_str db `b` `two` )
                    ?? p1 { T _ → {} F _ → = exit_code 3 }
                    ?? p2 { T _ → {} F _ → = exit_code 4 }
                    : !i NurlDbErr checkpoint_r ( env_checkpoint env )
                    ?? checkpoint_r {
                        T lsn → {
                            ( nurl_print `checkpoint ` )
                            ( nurl_print ( nurl_str_int lsn ) )
                            ( nurl_print `\n` )
                        }
                        F e → {
                            ( nurl_print `checkpoint ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 5
                        }
                    }
                    : !v NurlDbErr p3 ( database_put_str db `c` `three` )
                    ?? p3 { T _ → {} F _ → = exit_code 6 }
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → = exit_code 7 }
        }
    }
    ( env_config_free cfg )

    ( nurl_print `checkpoint-version ` )
    ( nurl_print ( nurl_str_int ( latest_page_checkpoint_version dir ) ) )
    ( nurl_print `\n` )
    : String page_path ( page_file_path dir )
    ( nurl_print `page-file-exists ` )
    ( nurl_print ? ( file_exists ( string_data page_path ) ) `T` `F` )
    ( nurl_print `\n` )
    ? ! ( file_exists ( string_data page_path ) ) { = exit_code 8 } {}
    ( string_free page_path )

    ? == exit_code 0 {
        : EnvConfig reopen_cfg ( env_config_default dir )
        = . reopen_cfg engine @ StorageEngine { PageV2 }
        = . reopen_cfg durability @ DurabilityPolicy { Sync }
        : !Environment NurlDbErr reopened ( env_open reopen_cfg )
        ?? reopened {
            F e → {
                ( nurl_print `reopen ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 9
            }
            T env2 → {
                : !Database NurlDbErr db_r2 ( env_open_database env2 `main` )
                ?? db_r2 {
                    T db2 → {
                        ( print_get_str `a` db2 `a` )
                        ( print_get_str `b` db2 `b` )
                        ( print_get_str `c` db2 `c` )
                        ( database_free db2 )
                    }
                    F e → {
                        ( nurl_print `reopen-db ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 10
                    }
                }
                : !v NurlDbErr closed2 ( env_close env2 )
                ?? closed2 { T _ → {} F _ → = exit_code 11 }
            }
        }
        ( env_config_free reopen_cfg )
    } {}

    ( cleanup_page_file_recovery_dir dir )
    ^ exit_code
}
