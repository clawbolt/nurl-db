$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_refactor_contract_dir s dir → v {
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

@ expect_get_str s label Database db s key s expected i fail_code → i {
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            : i ok ( nurl_str_eq ( string_data value ) expected )
            ( nurl_print label )
            ( nurl_print ` ` )
            ( nurl_print ( string_data value ) )
            ( nurl_print `\n` )
            ( string_free value )
            ? == ok 1 { ^ 0 } {}
            ^ fail_code
        }
        F empty → {
            ( string_free empty )
            ( nurl_print label )
            ( nurl_print ` missing\n` )
            ^ fail_code
        }
    }
}

@ expect_profile_error s label EnvConfig cfg i fail_code → i {
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            ( nurl_print label )
            ( nurl_print ` unexpected-open\n` )
            : !v NurlDbErr _ ( env_close env )
            ^ fail_code
        }
        F e → {
            ( nurl_print label )
            ( nurl_print ` ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e {
                DbProductionProfile → ^ 0
                _ → ^ fail_code
            }
        }
    }
}

@ main → i {
    : s dir `nurl_db_refactor_contract_test`
    ( cleanup_refactor_contract_dir dir )
    : ~ i exit_code 0

    : EnvConfig default_cfg ( env_config_default dir )
    ?? . default_cfg engine {
        Legacy → {
            ( nurl_print `default-engine legacy\n` )
        }
        PageV2 → {
            ( nurl_print `default-engine unexpected-page-v2\n` )
            = exit_code 10
        }
    }
    ( env_config_free default_cfg )

    ? == exit_code 0 {
        : EnvConfig legacy_prod ( env_config_default dir )
        = . legacy_prod production T
        : i r ( expect_profile_error `legacy-production` legacy_prod 20 )
        ? != r 0 { = exit_code r } {}
        ( env_config_free legacy_prod )
        ( cleanup_refactor_contract_dir dir )
    } {}

    ? == exit_code 0 {
        : EnvConfig weak_prod ( env_config_default dir )
        = . weak_prod engine @ StorageEngine { PageV2 }
        = . weak_prod durability @ DurabilityPolicy { NoSync }
        = . weak_prod production T
        : i r2 ( expect_profile_error `weak-page-v2-production` weak_prod 30 )
        ? != r2 0 { = exit_code r2 } {}
        ( env_config_free weak_prod )
        ( cleanup_refactor_contract_dir dir )
    } {}

    ? == exit_code 0 {
        : EnvConfig cfg ( env_config_default dir )
        = . cfg engine @ StorageEngine { PageV2 }
        = . cfg durability @ DurabilityPolicy { Sync }
        = . cfg production T
        : !Environment NurlDbErr opened ( env_open cfg )
        ?? opened {
            F e → {
                ( nurl_print `page-v2-open ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 40
            }
            T env → {
                : !Database NurlDbErr db_r ( env_open_database env `main` )
                ?? db_r {
                    F e → {
                        ( nurl_print `open-db ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 41
                    }
                    T db → {
                        : !v NurlDbErr put_r ( database_put_str db `refactor-key` `refactor-value` )
                        ?? put_r {
                            T _ → {}
                            F e → {
                                ( nurl_print `put ` )
                                ( nurl_print ( ndb_err_msg e ) )
                                ( nurl_print `\n` )
                                = exit_code 42
                            }
                        }
                        ? == exit_code 0 {
                            : i gr ( expect_get_str `get-before` db `refactor-key` `refactor-value` 43 )
                            ? != gr 0 { = exit_code gr } {}
                        } {}
                        ? == exit_code 0 {
                            : !i NurlDbErr cp_r ( env_checkpoint env )
                            ?? cp_r {
                                T lsn → {
                                    ( nurl_print `checkpoint ` )
                                    ( nurl_print ( nurl_str_int lsn ) )
                                    ( nurl_print `\n` )
                                }
                                F e → {
                                    ( nurl_print `checkpoint ` )
                                    ( nurl_print ( ndb_err_msg e ) )
                                    ( nurl_print `\n` )
                                    = exit_code 44
                                }
                            }
                        } {}
                        ( database_free db )
                    }
                }
                : !v NurlDbErr closed ( env_close env )
                ?? closed {
                    T _ → {}
                    F e → {
                        ( nurl_print `close ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        ? == exit_code 0 { = exit_code 45 } {}
                    }
                }
            }
        }
        ( env_config_free cfg )
    } {}

    ? == exit_code 0 {
        : EnvConfig reopen_cfg ( env_config_default dir )
        = . reopen_cfg engine @ StorageEngine { PageV2 }
        = . reopen_cfg durability @ DurabilityPolicy { Sync }
        = . reopen_cfg production T
        : !Environment NurlDbErr reopened ( env_open reopen_cfg )
        ?? reopened {
            F e → {
                ( nurl_print `reopen ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 50
            }
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    T db2 → {
                        : i gr2 ( expect_get_str `get-after` db2 `refactor-key` `refactor-value` 51 )
                        ? != gr2 0 { = exit_code gr2 } {}
                        ( database_free db2 )
                    }
                    F e → {
                        ( nurl_print `reopen-db ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 52
                    }
                }
                : !v NurlDbErr closed2 ( env_close env2 )
                ?? closed2 {
                    T _ → {}
                    F e → {
                        ( nurl_print `close2 ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        ? == exit_code 0 { = exit_code 53 } {}
                    }
                }
            }
        }
        ( env_config_free reopen_cfg )
    } {}

    ( cleanup_refactor_contract_dir dir )
    ^ exit_code
}
