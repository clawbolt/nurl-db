$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_legacy_regression_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ check_value Database db s key s expected s label → i {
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
    : s dir `nurl_db_legacy_regression_test`
    ( cleanup_legacy_regression_dir dir )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr p1 ( database_put_str db `alpha` `one` )
                    ?? p1 { T _ → ( nurl_print `put-alpha ok\n` ) F e → { ( nurl_print `put-alpha ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 } }
                    ? == exit_code 0 {
                        : !v NurlDbErr p2 ( database_put_int db 7 700 )
                        ?? p2 { T _ → ( nurl_print `put-int ok\n` ) F e → { ( nurl_print `put-int ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 11 } }
                    } {}
                    ( database_free db )
                }
                F e → {
                    ( nurl_print `db-open ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 12
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 13 } }
        }
        F e → {
            ( nurl_print `env-open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 14
        }
    }

    ? == exit_code 0 {
        : !Environment NurlDbErr reopened ( env_open cfg )
        ?? reopened {
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    T db2 → {
                        : i bad_alpha ( check_value db2 `alpha` `one` `reopen-alpha` )
                        ? != bad_alpha 0 { = exit_code 20 } {}
                        : ?i got_i ( database_get_int db2 7 )
                        ( nurl_print `reopen-int ` )
                        ?? got_i {
                            T value → {
                                ( nurl_print ( nurl_str_int value ) )
                                ( nurl_print `\n` )
                                ? != value 700 { = exit_code 21 } {}
                            }
                            F _ → {
                                ( nurl_print `none\n` )
                                = exit_code 22
                            }
                        }
                        ( database_free db2 )
                    }
                    F e → {
                        ( nurl_print `db-reopen ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 23
                    }
                }
                : !v NurlDbErr closed2 ( env_close env2 )
                ?? closed2 { T _ → {} F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 24 } }
            }
            F e → {
                ( nurl_print `env-reopen ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 25
            }
        }
    } {}

    ( env_config_free cfg )
    ( cleanup_legacy_regression_dir dir )
    ^ exit_code
}
